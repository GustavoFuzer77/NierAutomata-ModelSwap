// NierAutomata-ModelSwap: change the playable character's LOOK (model) in real time, keeping the character itself
// (behavior, stats, moves). NierFramework native plugin, API 1.6.
//
// How it works (reversed on build 0x6AC89519, see README.md):
//  1. A model override (set_model_override) for the player's behavior id makes the next spawn of that character use
//     the chosen visual. Without anything else it shows after a load / fast travel.
//  2. Real time: spawn a clone of the player's behavior at its position (the override gives it the look), clear its
//     "player controlled" flag (Pl0000+0x10B64: a fresh spawn has it set, it then reads the pad and the game's
//     setPlayerFromNPC refuses it), then call the game's Pl0000.setPlayerFromNPC on it: the clone becomes the player,
//     the old character becomes its buddy (AI partner).
//  3. Remove the old character:
//     - no partner before: the game's Pl0000.destroyBuddy on the new player removes it and the "Buddy/*" partner
//       entries (with an entry the game respawns a partner that disappears);
//     - a real partner before (9S): point the new player's buddy back to it and terminate only the old character.
//
// Game memory is only touched inside SEH guards; game functions are called on the game thread (on_update).

#include <Windows.h>

#include <atomic>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>

#include <imgui.h>

#include <nierframework/API.h>

namespace {
const NierFWFunctions* g_fn{};

// Pl0000 fields (NierFramework reversing, build 0x6AC89519).
constexpr uintptr_t PL_MODEL_ID = 0x5B8;            // uint32 behavior/model id; setPlayerFromNPC (+0x4F0DA0) accepts
                                                    // 0x10000, 0x10100-0x10101, 0x10200, 0x10203
constexpr uintptr_t PL_PLAYER_CONTROLLED = 0x10B64; // uint32, 1 = reads the pad; vtable+0x350 (+0x436850) returns it,
                                                    // the make-player function +0x7C23E0 clears it on the old player
constexpr uintptr_t PL_BUDDY = 0x1647C;             // uint32 handle of the partner (getBuddy +0x7C4610 reads it)
constexpr uintptr_t PL_CONTROL_TYPE = 0x16488;      // uint32 0 player, 1 buddy AI, 4 NPC

template <typename... Args> void log(NierFWLogLevel level, const char* fmt, Args... args) {
    char buffer[512]{};
    std::snprintf(buffer, sizeof(buffer), fmt, args...);
    char line[600]{};
    std::snprintf(line, sizeof(line), "[ModelSwap] %s", buffer);
    g_fn->log(level, line);
}

bool read_u32(uintptr_t address, uint32_t* out) {
    __try {
        *out = *reinterpret_cast<volatile uint32_t*>(address);
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
}

bool write_u32(uintptr_t address, uint32_t value) {
    __try {
        *reinterpret_cast<volatile uint32_t*>(address) = value;
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
}

// void Class::fn() on `object` (the game's script functions take only `this`).
bool call_member(const char* name, uintptr_t object) {
    const auto fn = g_fn->script_function(name);
    if (fn == 0 || object == 0) {
        log(NIERFW_LOG_ERROR, "%s unavailable (function %llX, object %llX)", name, static_cast<unsigned long long>(fn),
            static_cast<unsigned long long>(object));
        return false;
    }
    __try {
        reinterpret_cast<void (*)(uintptr_t)>(fn)(object);
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        log(NIERFW_LOG_ERROR, "%s faulted", name);
        return false;
    }
}

uint32_t field(uint32_t handle, uintptr_t offset) {
    const auto behavior = g_fn->entity_get_behavior(handle);
    uint32_t v{};
    return behavior != 0 && read_u32(behavior + offset, &v) ? v : 0;
}

bool is_playable(uint32_t model) {
    return model == 0x10000 || model == 0x10100 || model == 0x10101 || model == 0x10200 || model == 0x10203;
}

struct Look {
    const char* name;
    uint32_t visual; // 0 = the character's own model
};
constexpr Look LOOKS[] = {
    {"Own model", 0},
    {"2B", 0x10000},
    {"9S", 0x10200},
    {"A2", 0x10100},
    {"Commander", 0x11020},
    {"Anemone", 0x11030},
    {"Devola/Popola A", 0x11040}, // the twins' two models (seen live in the Resistance camp)
    {"Devola/Popola B", 0x11050},
    {"Bunker YoRHa NPC", 0x12000},
    // ... to do - get others characters
};

// --- Real-time swap: a small state machine run by on_update (game thread). UI requests go through atomics. ---
enum class Step { Idle, WaitModels, Spawn, TakeControl, RemoveOld };
Step g_step{Step::Idle};
std::atomic<int32_t> g_request{-1}; // visual to apply (0 = own model), -1 = none
std::atomic_bool g_switch_request{false}; // "Switch to partner" pressed
std::atomic<bool> g_realtime{true};
uint32_t g_behavior{}, g_visual{}, g_old{}, g_clone{}, g_partner{};
int32_t g_old_hp{};
int g_ticks{};
char g_status[160]{"Idle"};

void set_status(const char* text) {
    std::snprintf(g_status, sizeof(g_status), "%s", text);
    log(NIERFW_LOG_INFO, "%s", text);
}

void fail(const char* why) {
    set_status(why);
    if (g_clone != 0 && g_clone != g_fn->get_player_handle() && g_fn->entity_is_valid(g_clone)) {
        call_member("Behavior.terminate", g_fn->entity_get_behavior(g_clone)); // a stray clone: neither player nor buddy
    }
    g_clone = 0;
    g_step = Step::Idle;
}

void start(uint32_t visual) {
    const auto player = g_fn->get_player_handle();
    const auto behavior = player != 0 ? field(player, PL_MODEL_ID) : 0;

    if (!is_playable(behavior)) {
        set_status("No playable character (2B / 9S / A2) controlled");
        return;
    }

    g_behavior = behavior;
    g_visual = visual == behavior ? 0 : visual; // its own model: no rule
                                                //
    g_fn->set_model_override(g_behavior, g_visual, nullptr, 0);

    if (!g_realtime) {
        set_status("Look set: shows after the next load / fast travel");
        return;
    }

    g_old = player;
    g_ticks = 0;
    g_step = Step::WaitModels;

    set_status("Loading the model...");
}

// Control goes to the partner (the buddy-controlled character the player points to): the game's Pl0000.changePlayer,
// called on the partner like nier.player.swap does. Game thread.
void switch_to_partner() {
    const auto player = g_fn->get_player_handle();
    const auto partner = player != 0 ? field(player, PL_BUDDY) : 0;
    if (partner == 0 || !g_fn->entity_is_valid(partner) || field(partner, PL_CONTROL_TYPE) != 1) {
        set_status("No partner to switch to");
        return;
    }
    if (!call_member("Pl0000.changePlayer", g_fn->entity_get_behavior(partner))) {
        set_status("Switch to partner failed (see log)");
        return;
    }
    set_status("Switched to the partner: apply a look to change its look");
}

void tick() {
    if (g_switch_request.exchange(false) && g_step == Step::Idle) {
        switch_to_partner();
    }
    if (const auto req = g_request.exchange(-1); req >= 0 && g_step == Step::Idle) {
        start(static_cast<uint32_t>(req));
    }

    if (g_step == Step::Idle) {
        return;
    }

    ++g_ticks;

    if (g_fn->get_player_handle() == 0 || !g_fn->entity_is_valid(g_old)) {
        fail("Cancelled: the player changed (loading?)");
        return;
    }

    switch (g_step) {
    case Step::WaitModels:
        // The framework only rewrites the spawn once the visual's files (and its paired variant) are loaded.
        if (g_visual == 0 || g_fn->is_model_loaded(g_visual)) {
            if (g_ticks >= 15) { // margin for the paired variant, requested with it
                g_step = Step::Spawn;
            }
        } else if (g_ticks > 60 * 15) {
            fail("Timed out loading the model");
        }
        break;

    case Step::Spawn: {
        NierFWVec3 pos{};
        if (!g_fn->entity_get_position(g_old, &pos)) {
            fail("No player position");
            break;
        }
        int32_t hp{}, hp_max{};
        g_old_hp = g_fn->entity_get_hp(g_old, &hp, &hp_max) ? hp : 0;
        // The real partner (9S...) if any: a buddy-controlled character the old player points to.
        const auto partner = field(g_old, PL_BUDDY);

        g_partner = partner != 0 && g_fn->entity_is_valid(partner) && field(partner, PL_CONTROL_TYPE) == 1 ? partner : 0;
        g_clone = g_fn->spawn("partner", g_behavior, g_behavior, &pos);

        if (g_clone == 0) {
            fail("The game did not spawn the new character");
            break;
        }

        g_ticks = 0;
        g_step = Step::TakeControl;

        break;
    }

    case Step::TakeControl: {
        const auto clone = g_fn->entity_get_behavior(g_clone);
        if (clone == 0) {
            if (g_ticks > 120) {
                fail("The new character never appeared");
            }
            break;
        }
        if (!write_u32(clone + PL_PLAYER_CONTROLLED, 0) || !call_member("Pl0000.setPlayerFromNPC", clone)) {
            fail("setPlayerFromNPC failed");
            break;
        }
        if (g_fn->get_player_handle() != g_clone) {
            fail("The game refused the new character");
            break;
        }
        if (g_old_hp > 0) {
            g_fn->entity_set_hp(g_clone, g_old_hp);
        }
        g_step = Step::RemoveOld;
        break;
    }

    case Step::RemoveOld: {
        const auto player = g_fn->entity_get_behavior(g_clone);
        if (g_partner == 0) {
            // Removes the old character (now our buddy) and the Buddy/* entries, or the game respawns it.
            call_member("Pl0000.destroyBuddy", player);
        } else {
            // Keep the real partner: point our buddy back to it, then remove only the old character.
            write_u32(player + PL_BUDDY, g_partner);
            call_member("Behavior.terminate", g_fn->entity_get_behavior(g_old));
        }
        char text[160]{};
        std::snprintf(text, sizeof(text), "Done: player %08X (was %08X), look %X%s", g_clone, g_old, g_visual,
            g_partner != 0 ? ", partner kept" : "");
        g_clone = 0;
        g_step = Step::Idle;
        set_status(text);
        break;
    }

    default:
        g_step = Step::Idle;
        break;
    }
}

void on_update(void*) {
    tick();
}

int g_selected{1};
char g_custom[16]{"10100"};

void on_draw_ui(void*) {
    if (!ImGui::CollapsingHeader("Model Swap", ImGuiTreeNodeFlags_DefaultOpen)) {
        return;
    }
    const auto player = g_fn->get_player_handle();
    const auto model = player != 0 ? field(player, PL_MODEL_ID) : 0;
    ImGui::Text("Character: %X%s", model, is_playable(model) ? "" : " (not playable)");

    for (int i = 0; i < static_cast<int>(sizeof(LOOKS) / sizeof(LOOKS[0])); ++i) {
        ImGui::RadioButton(LOOKS[i].name, &g_selected, i);
        if (i % 4 != 3) {
            ImGui::SameLine();
        }
    }
    ImGui::NewLine();
    ImGui::RadioButton("Model id (hex)", &g_selected, -1);
    ImGui::SameLine();
    ImGui::SetNextItemWidth(90.0f);
    ImGui::InputText("##custom", g_custom, sizeof(g_custom), ImGuiInputTextFlags_CharsHexadecimal);

    bool realtime = g_realtime;
    if (ImGui::Checkbox("Apply now (respawn the character in place)", &realtime)) {
        g_realtime = realtime;
    }
    if (ImGui::Button("Apply")) {
        const auto visual = g_selected >= 0 ? LOOKS[g_selected].visual : static_cast<uint32_t>(std::strtoul(g_custom, nullptr, 16));
        g_request = static_cast<int32_t>(visual);
    }
    ImGui::SameLine();
    if (ImGui::Button("Switch to partner")) {
        g_switch_request = true;
    }
    if (ImGui::IsItemHovered()) {
        ImGui::SetTooltip("Take control of your partner (9S...), then Apply to change its look");
    }
    ImGui::SameLine();
    if (ImGui::Button("Forget looks")) {
        g_fn->clear_model_overrides(); // spawns use their own models again (the current character keeps its look)
        set_status("Looks cleared (the next load shows the own model)");
    }
    ImGui::TextWrapped("%s", g_status);
}
} // namespace

extern "C" __declspec(dllexport) void nierfw_plugin_required_version(NierFWPluginVersion* out) {
    out->major = 1;
    out->minor = 6; // set_model_override, spawn, script_function, entity_get_behavior
}

extern "C" __declspec(dllexport) bool nierfw_plugin_initialize(const NierFWPluginInitParam* param) {
    g_fn = param->functions;
    if (g_fn->size < offsetof(NierFWFunctions, entity_get_behavior) + sizeof(void*)) {
        g_fn->log(NIERFW_LOG_ERROR, "[ModelSwap] needs NierFramework API 1.6");
        return false;
    }
    if (const auto ctx = g_fn->get_imgui_context(); ctx != nullptr) {
        void* alloc{};
        void* free{};
        void* user{};
        g_fn->get_imgui_allocators(&alloc, &free, &user);
        ImGui::SetAllocatorFunctions(reinterpret_cast<ImGuiMemAllocFunc>(alloc), reinterpret_cast<ImGuiMemFreeFunc>(free), user);
        ImGui::SetCurrentContext(static_cast<ImGuiContext*>(ctx));
        g_fn->on_draw_ui(&on_draw_ui, nullptr);
    }
    g_fn->on_update(&on_update, nullptr);
    log(NIERFW_LOG_INFO, "initialized");
    return true;
}
