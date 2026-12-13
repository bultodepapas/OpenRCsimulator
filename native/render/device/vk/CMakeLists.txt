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
        DEPENDS "${source}" frame.glsl VERBATIM)
    target_sources(shadow_lab PRIVATE "${output}")
endfunction()

add_executable(shadow_lab lab.cpp stik_check.cpp)
target_link_libraries(shadow_lab PRIVATE scene_v1 Vulkan::Vulkan glfw)
target_compile_definitions(shadow_lab PRIVATE LAB_SHADERS="${CMAKE_CURRENT_BINARY_DIR}")
lab_shader(stik_depth stik.vert -DLIGHT_PASS)
lab_shader(stik_eye stik.vert)
lab_shader(stik_color stik.frag)
lab_shader(light scene.vert -DLIGHT_PASS)
lab_shader(actor scene.vert -DLIGHT_PASS -DACTOR)
lab_shader(split receiver.frag -DSPLIT)
lab_shader(dark receiver.frag -DOFF -DNO_BEAM)
lab_shader(eye scene.vert)
lab_shader(lit receiver.frag)
lab_shader(off receiver.frag -DOFF)

option(SHADOW_VK_TESTS "Run the Vulkan presentation fixture on a usable display" OFF)
if(SHADOW_VK_TESTS)
    function(vk_case name mode)
        set(tape "${CMAKE_BINARY_DIR}/shelter.bin")
        if(mode STREQUAL "stik")
            set(tape "${SHADOW_STIK_FIXTURE}")
        endif()
        add_test(NAME shadow_vk_${name}
            COMMAND "${CMAKE_COMMAND}" "-DPROGRAM=$<TARGET_FILE:shadow_lab>"
                    "-DTAPE=${tape}" "-DMODE=${mode}"
                    "-DFAULT=${ARGV2}" "-DEXPECT=${ARGV3}"
                    -P "${CMAKE_CURRENT_SOURCE_DIR}/check_run.cmake")
        set_tests_properties(shadow_vk_${name} PROPERTIES
            FIXTURES_REQUIRED shelter_tape RUN_SERIAL TRUE TIMEOUT 90)
    endfunction()
    if(SHADOW_STIK_FIXTURE)
        vk_case(stik stik)
        vk_case(stik_stale stik stale "Stik camera mismatch")
        vk_case(stik_color stik color "wrong Stik ground color")
        vk_case(stik_wire stik wire "missing nose strut depth")
        vk_case(stik_wheel stik wheel "Stik camera mismatch")
    endif()
    foreach(mode off hard pcf split half undersized dark)
        vk_case(${mode} ${mode})
    endforeach()
    vk_case(allocation hard allocation "injected depth allocation refusal")
    vk_case(pipeline hard pipeline "injected missing pipeline")
    vk_case(readback hard readback "wrong surface or stale stamp")
    vk_case(actor_lost split omit "linear light mismatch")
    vk_case(flip hard flip "linear light mismatch")
endif()
