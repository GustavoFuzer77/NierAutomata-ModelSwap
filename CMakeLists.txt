# NierAutomata-ModelSwap: native NierFramework plugin (built with the framework while it sits in its mods/ folder).
add_library(model_swap SHARED src/Plugin.cpp)
target_include_directories(model_swap PRIVATE ${CMAKE_SOURCE_DIR}/include)
# Same Dear ImGui as the framework; the context/allocators are shared at runtime.
target_link_libraries(model_swap PRIVATE imgui)
if(MSVC)
    target_compile_options(model_swap PRIVATE /W4 /permissive-)
endif()
set_target_properties(model_swap PROPERTIES FOLDER mods)
set_property(GLOBAL APPEND PROPERTY NIERFW_MOD_PLUGINS model_swap)
