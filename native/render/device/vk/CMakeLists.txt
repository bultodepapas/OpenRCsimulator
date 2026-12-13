find_package(Vulkan 1.3 REQUIRED)
find_package(glfw3 3.3 REQUIRED)
find_program(GLSLANG glslangValidator REQUIRED)
find_program(SPIRV_VAL spirv-val REQUIRED)

function(lab_shader name source)
    set(output "${CMAKE_CURRENT_BINARY_DIR}/${name}.spv")
    add_custom_command(OUTPUT "${output}"
        COMMAND "${GLSLANG}" -V --target-env vulkan1.3 ${ARGN}
                "${CMAKE_CURRENT_SOURCE_DIR}/${source}" -o "${output}"
        COMMAND "${SPIRV_VAL}" --target-env vulkan1.3 "${output}"
        DEPENDS "${source}" frame.glsl ../horizon.inc VERBATIM)
    set(modules ${modules} "${output}" PARENT_SCOPE)
endfunction()

add_executable(shadow_lab lab.cpp ../stik_check.cpp)
target_link_libraries(shadow_lab PRIVATE shadow_core Vulkan::Vulkan glfw)
lab_shader(stik_depth stik.vert -DLIGHT_PASS)
lab_shader(stik_eye stik.vert)
lab_shader(stik_color stik.frag)
lab_shader(stik_split stik.frag -DSTIK_SPLIT)
lab_shader(stik_present stik.frag -DPRESENT_ONLY)
lab_shader(stik_ground stik.frag -DRUNWAY)
lab_shader(stik_ground_present stik.frag -DRUNWAY -DPRESENT_ONLY)
lab_shader(light scene.vert -DLIGHT_PASS)
lab_shader(actor scene.vert -DLIGHT_PASS -DACTOR)
lab_shader(split receiver.frag -DSPLIT)
lab_shader(dark receiver.frag -DOFF -DNO_BEAM)
lab_shader(eye scene.vert)
lab_shader(lit receiver.frag)
lab_shader(horizon horizon.frag)
lab_shader(off receiver.frag -DOFF)
embed_shaders(${modules})

option(SHADOW_VK_TESTS "Run the Vulkan presentation fixture on a usable display" OFF)
if(SHADOW_VK_TESTS)
    include(../device_tests.cmake)
endif()
