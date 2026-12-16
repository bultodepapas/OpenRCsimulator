function(device_case name mode)
    set(tape "${CMAKE_BINARY_DIR}/shelter.bin")
    set(required shelter_tape)
    if(mode STREQUAL "section" OR mode STREQUAL "cascade" OR mode STREQUAL "cascade-zoom")
        set(tape "${CMAKE_BINARY_DIR}/section.bin")
        set(required section_tape)
    elseif(mode STREQUAL "wreck" OR mode STREQUAL "contact" OR mode MATCHES "^phase-" OR mode STREQUAL "asset" OR mode STREQUAL "sided" OR mode STREQUAL "self" OR mode STREQUAL "tail" OR mode STREQUAL "apron" OR mode MATCHES "^apron-(split|fade|grid|grid-d16|mask|crop|pan|zoom|zoom-crop)$")
        set(tape "${STIK_ASSET}")
    elseif(mode STREQUAL "stik")
        set(tape "${SHADOW_STIK_FIXTURE}")
    elseif(mode STREQUAL "landing")
        set(tape "${SHADOW_LANDING_FIXTURE}")
    endif()
    add_test(NAME shadow_${SHADOW_DEVICE}_${name}
        COMMAND "${CMAKE_COMMAND}" "-DPROGRAM=$<TARGET_FILE:shadow_lab>"
                "-DDEVICE=${SHADOW_DEVICE}" "-DTAPE=${tape}" "-DMODE=${mode}"
                "-DFAULT=${ARGV2}" "-DEXPECT=${ARGV3}"
                -P "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/check_run.cmake")
    set_tests_properties(shadow_${SHADOW_DEVICE}_${name} PROPERTIES
        FIXTURES_REQUIRED ${required} RUN_SERIAL TRUE TIMEOUT 90)
endfunction()
foreach(part wire sleeve_left hub_nose tire_nose tire_left tire_right)
    device_case(phase_${part} phase-${part})
endforeach()
device_case(phase_collapse phase-wire collapse "collapsed Stik phase")
device_case(phase_shift phase-wire shift "Stik phase raster mismatch")
device_case(wreck wreck)
device_case(wreck_frozen wreck frozen "Stik camera mismatch")
require_cases(shadow_${SHADOW_DEVICE}_wreck shadow_${SHADOW_DEVICE}_wreck_frozen)
device_case(asset asset)
device_case(sided sided)
add_test(NAME shadow_${SHADOW_DEVICE}_strut_circuit COMMAND Python3::Interpreter -B
    "${PROJECT_SOURCE_DIR}/tests/shadows/stik_strut.py" "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}"
    "${PROJECT_SOURCE_DIR}/../research/native-shadows/stik-circuit-2026-12-16.txt.gz" "${SHADOW_DEVICE}")
set_tests_properties(shadow_${SHADOW_DEVICE}_strut_circuit PROPERTIES RUN_SERIAL TRUE TIMEOUT 180)
require_cases(shadow_${SHADOW_DEVICE}_strut_circuit)
device_case(self self)
device_case(tail tail)
device_case(tail_stale tail stale-hinge "wrong rudder shadow on elevator")
require_cases(shadow_${SHADOW_DEVICE}_tail shadow_${SHADOW_DEVICE}_tail_stale)
device_case(contact contact)
device_case(contact_old contact old-map "Stik runway projection mismatch")
device_case(apron apron)
device_case(apron_split apron-split)
device_case(apron_fade apron-fade)
device_case(apron_grid apron-grid)
if(SHADOW_DEVICE STREQUAL "vk")
    device_case(apron_d16 apron-grid-d16)
    device_case(apron_d16_origin apron-grid-d16 origin "Stik map ownership mismatch")
    device_case(apron_d16_decode apron-grid-d16 decode "Stik D16 depth mismatch")
    set_tests_properties(shadow_vk_apron_d16 PROPERTIES TIMEOUT 240)
    require_cases(shadow_vk_apron_d16 shadow_vk_apron_d16_origin shadow_vk_apron_d16_decode)
endif()
device_case(apron_mask apron-mask)
device_case(apron_pan apron-pan)
device_case(apron_zoom apron-zoom)
device_case(apron_zoom_crop apron-zoom-crop)
device_case(apron_zoom_lens apron-zoom lens-lag "Stik camera mismatch")
device_case(apron_zoom_backup apron-zoom bad-backup "Stik split fallback changed color")
device_case(apron_zoom_lag apron-zoom lag "Stik split visibility mismatch")
device_case(apron_zoom_cull apron-zoom-crop cull "missing or duplicate caster draw")
require_cases(shadow_${SHADOW_DEVICE}_apron_zoom shadow_${SHADOW_DEVICE}_apron_zoom_crop
    shadow_${SHADOW_DEVICE}_apron_zoom_lens shadow_${SHADOW_DEVICE}_apron_zoom_lag
    shadow_${SHADOW_DEVICE}_apron_zoom_cull shadow_${SHADOW_DEVICE}_apron_zoom_backup)
device_case(apron_mask_lag apron-pan mask-lag "Stik camera mismatch")
device_case(apron_field_lag apron-pan field-lag "Stik map ownership mismatch")
device_case(apron_actor_lag apron-pan actor-lag "Stik map ownership mismatch")
device_case(apron_eye_lag apron-pan eye-lag "Stik camera mismatch")
require_cases(shadow_${SHADOW_DEVICE}_apron_pan shadow_${SHADOW_DEVICE}_apron_mask_lag
    shadow_${SHADOW_DEVICE}_apron_field_lag shadow_${SHADOW_DEVICE}_apron_actor_lag shadow_${SHADOW_DEVICE}_apron_eye_lag)
device_case(apron_crop apron-crop)
device_case(apron_crop_cull apron-crop cull "missing or duplicate caster draw")
require_cases(shadow_${SHADOW_DEVICE}_apron_crop shadow_${SHADOW_DEVICE}_apron_crop_cull)
device_case(apron_origin apron-grid origin "Stik map ownership mismatch")
device_case(apron_shared apron-grid shared "Stik split visibility mismatch")
device_case(apron_cull apron-mask cull "Stik map ownership mismatch")
require_cases(shadow_${SHADOW_DEVICE}_apron_grid shadow_${SHADOW_DEVICE}_apron_mask
    shadow_${SHADOW_DEVICE}_apron_origin shadow_${SHADOW_DEVICE}_apron_shared shadow_${SHADOW_DEVICE}_apron_cull)
device_case(apron_lag apron-fade lag "Stik split visibility mismatch")
require_cases(shadow_${SHADOW_DEVICE}_apron_fade shadow_${SHADOW_DEVICE}_apron_lag)
device_case(apron_joint apron-split joint "Stik split visibility mismatch")
device_case(apron_clipped apron-split clipped "Stik map ownership mismatch")
device_case(apron_swap apron-split swap "Stik map ownership mismatch")
device_case(apron_duplicate apron-split duplicate "missing or duplicate caster draw")
device_case(apron_unfit apron-split unfit "1 m Stik map too small with no backup")
device_case(apron_strut apron-split strut "Stik isolated part depth mismatch")
device_case(apron_roof apron roof "Stik self-shadow mismatch")
device_case(apron_flat apron flat "Stik camera mismatch")
device_case(no_self self no-self "Stik self-shadow mismatch")
device_case(sided_eye sided reverse "Stik camera mismatch")
device_case(sided_light sided reverse-depth "missing nose strut depth")
device_case(asset_backlight asset backlight "Stik lighting mismatch")
device_case(asset_wire asset wire "missing nose strut depth")
find_package(Python3 3.9 REQUIRED COMPONENTS Interpreter)
add_test(NAME shadow_${SHADOW_DEVICE}_capture COMMAND Python3::Interpreter -B
    "${PROJECT_SOURCE_DIR}/../tools/shadows/test_native_capture.py" "${CMAKE_BINARY_DIR}/shelter.bin"
    "$<TARGET_FILE:shadow_lab>" "$<TARGET_FILE:shadow_pair_stats>" "${SHADOW_DEVICE}")
set_tests_properties(shadow_${SHADOW_DEVICE}_capture PROPERTIES
    FIXTURES_REQUIRED shelter_tape RUN_SERIAL TRUE TIMEOUT 240)
require_cases(shadow_${SHADOW_DEVICE}_capture)

if(SHADOW_FLIGHT_STREAM)
    if(NOT SHADOW_BUILD_STIK_STREAM AND NOT EXISTS "${SHADOW_FLIGHT_STREAM}")
        message(FATAL_ERROR "Missing SHADOW_FLIGHT_STREAM")
    endif()
    if(SHADOW_DEVICE STREQUAL "metal")
        set(direct_option --color-only)
        add_test(NAME shadow_metal_color_pair COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/window_pair.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" metal)
        set_tests_properties(shadow_metal_color_pair PROPERTIES RUN_SERIAL TRUE TIMEOUT 120)
        add_test(NAME shadow_metal_club_pair COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/window_pair.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" club metal)
        set_tests_properties(shadow_metal_club_pair PROPERTIES RUN_SERIAL TRUE TIMEOUT 120)
    else()
        set(direct_option --present)
    endif()
    add_test(NAME shadow_${SHADOW_DEVICE}_flight_off COMMAND Python3::Interpreter -B
        "${PROJECT_SOURCE_DIR}/tests/shadows/flight_off.py" "${SHADOW_FLIGHT_STREAM}"
        "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" "${direct_option}")
    set_tests_properties(shadow_${SHADOW_DEVICE}_flight_off PROPERTIES RUN_SERIAL TRUE TIMEOUT 90)
    add_test(NAME shadow_${SHADOW_DEVICE}_contact_session COMMAND Python3::Interpreter -B
        "${PROJECT_SOURCE_DIR}/tests/shadows/contact.py" "${SHADOW_FLIGHT_STREAM}"
        "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" "${direct_option}")
    add_test(NAME shadow_${SHADOW_DEVICE}_contact_low COMMAND Python3::Interpreter -B
        "${PROJECT_SOURCE_DIR}/tests/shadows/contact.py" "${SHADOW_FLIGHT_STREAM}"
        "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" "${direct_option}" low)
    set_tests_properties(shadow_${SHADOW_DEVICE}_contact_session shadow_${SHADOW_DEVICE}_contact_low
        PROPERTIES RUN_SERIAL TRUE TIMEOUT 120)
    add_test(NAME shadow_${SHADOW_DEVICE}_direct COMMAND Python3::Interpreter -B
        "${PROJECT_SOURCE_DIR}/tests/shadows/flight.py" "${SHADOW_FLIGHT_STREAM}"
        "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" "${direct_option}")
    set_tests_properties(shadow_${SHADOW_DEVICE}_direct PROPERTIES RUN_SERIAL TRUE TIMEOUT 90)
    if(SHADOW_BUILD_STIK_STREAM)
        add_test(NAME shadow_${SHADOW_DEVICE}_apron_flight COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/apron_flight.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}")
        set_tests_properties(shadow_${SHADOW_DEVICE}_apron_flight PROPERTIES RUN_SERIAL TRUE TIMEOUT 270)
        require_cases(shadow_${SHADOW_DEVICE}_apron_flight)
        if(SHADOW_DEVICE STREQUAL "vk")
            add_test(NAME shadow_vk_apron_d16_flight COMMAND Python3::Interpreter -B
                "${PROJECT_SOURCE_DIR}/tests/shadows/apron_flight.py" "${SHADOW_FLIGHT_STREAM}"
                "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" vk projected)
            set_tests_properties(shadow_vk_apron_d16_flight PROPERTIES RUN_SERIAL TRUE TIMEOUT 270)
            require_cases(shadow_vk_apron_d16_flight)
        endif()
        add_test(NAME shadow_${SHADOW_DEVICE}_pilot_station COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/station.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}"
            "${PROJECT_SOURCE_DIR}/../research/native-shadows/stik-finals-2026-12-16.bin.gz")
        set_tests_properties(shadow_${SHADOW_DEVICE}_pilot_station PROPERTIES RUN_SERIAL TRUE TIMEOUT 210)
        require_cases(shadow_${SHADOW_DEVICE}_pilot_station)
        add_test(NAME shadow_${SHADOW_DEVICE}_station_rays COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/station_rays.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}"
            "${PROJECT_SOURCE_DIR}/../research/native-shadows/stik-finals-2026-12-16.bin.gz")
        set_tests_properties(shadow_${SHADOW_DEVICE}_station_rays PROPERTIES RUN_SERIAL TRUE TIMEOUT 360)
        require_cases(shadow_${SHADOW_DEVICE}_station_rays)
        foreach(scenario gear sun east aa detail large)
            set(case_name shadow_${SHADOW_DEVICE}_station_${scenario})
            add_test(NAME ${case_name} COMMAND Python3::Interpreter -B
                "${PROJECT_SOURCE_DIR}/tests/shadows/station.py" "${SHADOW_FLIGHT_STREAM}"
                "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}"
                "${PROJECT_SOURCE_DIR}/../research/native-shadows/stik-finals-2026-12-16.bin.gz" ${scenario})
            set_tests_properties(${case_name} PROPERTIES RUN_SERIAL TRUE TIMEOUT 210)
            require_cases(${case_name})
        endforeach()
        set_tests_properties(shadow_${SHADOW_DEVICE}_station_sun shadow_${SHADOW_DEVICE}_station_detail
            shadow_${SHADOW_DEVICE}_station_large PROPERTIES TIMEOUT 360)
        add_test(NAME shadow_${SHADOW_DEVICE}_pilot_lens COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/apron_flight.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" pilot)
        set_tests_properties(shadow_${SHADOW_DEVICE}_pilot_lens PROPERTIES RUN_SERIAL TRUE TIMEOUT 210)
        require_cases(shadow_${SHADOW_DEVICE}_pilot_lens)
        add_test(NAME shadow_${SHADOW_DEVICE}_pilot_resolve COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/apron_flight.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" resolve)
        set_tests_properties(shadow_${SHADOW_DEVICE}_pilot_resolve PROPERTIES RUN_SERIAL TRUE TIMEOUT 210)
        require_cases(shadow_${SHADOW_DEVICE}_pilot_resolve)
        foreach(side 1024 2048)
            set(case shadow_${SHADOW_DEVICE}_tail_flight)
            if(side EQUAL 2048)
                string(APPEND case _large)
            endif()
            add_test(NAME ${case} COMMAND Python3::Interpreter -B
                "${PROJECT_SOURCE_DIR}/tests/shadows/tail_flight.py" "${SHADOW_FLIGHT_STREAM}"
                "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" "${side}")
            set_tests_properties(${case} PROPERTIES RUN_SERIAL TRUE TIMEOUT 240
                ENVIRONMENT "DISPLAY=;WAYLAND_DISPLAY=")
            require_cases(${case})
        endforeach()
        foreach(heading east west)
            set(case shadow_${SHADOW_DEVICE}_gear_${heading})
            add_test(NAME ${case} COMMAND Python3::Interpreter -B
                "${PROJECT_SOURCE_DIR}/tests/shadows/gear_flight.py" "${SHADOW_FLIGHT_STREAM}"
                "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" "${heading}")
            set_tests_properties(${case} PROPERTIES RUN_SERIAL TRUE TIMEOUT 330
                ENVIRONMENT "DISPLAY=;WAYLAND_DISPLAY=")
            require_cases(${case})
        endforeach()
        add_test(NAME shadow_${SHADOW_DEVICE}_view_edit COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/view_edit.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}")
        set_tests_properties(shadow_${SHADOW_DEVICE}_view_edit PROPERTIES RUN_SERIAL TRUE TIMEOUT 150)
        require_cases(shadow_${SHADOW_DEVICE}_view_edit)
        add_test(NAME shadow_${SHADOW_DEVICE}_incident_session COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/incident_session.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" "${direct_option}")
        set_tests_properties(shadow_${SHADOW_DEVICE}_incident_session PROPERTIES RUN_SERIAL TRUE TIMEOUT 90)
        add_test(NAME shadow_${SHADOW_DEVICE}_incident_pair COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/incident_pair.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" "${direct_option}")
        set_tests_properties(shadow_${SHADOW_DEVICE}_incident_pair PROPERTIES RUN_SERIAL TRUE TIMEOUT 180)
        require_cases(shadow_${SHADOW_DEVICE}_incident_pair)
        add_test(NAME shadow_${SHADOW_DEVICE}_moving_session COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/moving_session.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" "${direct_option}"
            "$<TARGET_FILE:shadow_flight_input>")
        set_tests_properties(shadow_${SHADOW_DEVICE}_moving_session PROPERTIES RUN_SERIAL TRUE TIMEOUT 180)
        foreach(support IN ITEMS mesh contact-mesh)
            string(REPLACE "-" "_" suffix "${support}")
            set(case shadow_${SHADOW_DEVICE}_moving_${suffix})
            add_test(NAME ${case} COMMAND Python3::Interpreter -B
                "${PROJECT_SOURCE_DIR}/tests/shadows/moving_session.py" "${SHADOW_FLIGHT_STREAM}"
                "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" --color-only
                "$<TARGET_FILE:shadow_flight_input>" flight-${support})
            set_tests_properties(${case} PROPERTIES RUN_SERIAL TRUE TIMEOUT 180
                ENVIRONMENT "DISPLAY=;WAYLAND_DISPLAY=")
            require_cases(${case})
        endforeach()
        require_cases(shadow_${SHADOW_DEVICE}_moving_session)
        if(SHADOW_DEVICE STREQUAL "vk")
            add_test(NAME shadow_vk_moving_offscreen COMMAND Python3::Interpreter -B
                "${PROJECT_SOURCE_DIR}/tests/shadows/moving_session.py" "${SHADOW_FLIGHT_STREAM}"
                "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" vk --color-only "$<TARGET_FILE:shadow_flight_input>")
            set_tests_properties(shadow_vk_moving_offscreen PROPERTIES RUN_SERIAL TRUE TIMEOUT 180
                ENVIRONMENT "DISPLAY=;WAYLAND_DISPLAY=")
            require_cases(shadow_vk_moving_offscreen)
        endif()
        add_test(NAME shadow_${SHADOW_DEVICE}_impact COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/impact.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" "${direct_option}")
        add_test(NAME shadow_${SHADOW_DEVICE}_breakup COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/breakup.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" "${direct_option}")
        add_test(NAME shadow_${SHADOW_DEVICE}_crossing COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/crossing.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" "${direct_option}")
        add_test(NAME shadow_${SHADOW_DEVICE}_mesh_floor COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/articulated.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}")
        set_tests_properties(shadow_${SHADOW_DEVICE}_mesh_floor PROPERTIES RUN_SERIAL TRUE TIMEOUT 180)
        require_cases(shadow_${SHADOW_DEVICE}_mesh_floor)
        add_test(NAME shadow_${SHADOW_DEVICE}_articulated COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/articulated.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" "${direct_option}")
        add_test(NAME shadow_${SHADOW_DEVICE}_aftermath COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/aftermath.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" "${direct_option}")
        set_tests_properties(shadow_${SHADOW_DEVICE}_impact shadow_${SHADOW_DEVICE}_breakup shadow_${SHADOW_DEVICE}_crossing shadow_${SHADOW_DEVICE}_articulated shadow_${SHADOW_DEVICE}_aftermath
            PROPERTIES RUN_SERIAL TRUE TIMEOUT 180)
        require_cases(shadow_${SHADOW_DEVICE}_impact shadow_${SHADOW_DEVICE}_breakup shadow_${SHADOW_DEVICE}_crossing shadow_${SHADOW_DEVICE}_articulated shadow_${SHADOW_DEVICE}_aftermath)
    endif()
    if(APPLE OR CMAKE_SYSTEM_NAME STREQUAL "Linux")
        add_test(NAME shadow_${SHADOW_DEVICE}_pilot_channel COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/pilot_channel.py" "${SHADOW_FLIGHT_STREAM}")
        set_tests_properties(shadow_${SHADOW_DEVICE}_pilot_channel PROPERTIES TIMEOUT 20)
        add_test(NAME shadow_${SHADOW_DEVICE}_motion_clock COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/motion_test.py" "${SHADOW_FLIGHT_STREAM}")
        set_tests_properties(shadow_${SHADOW_DEVICE}_motion_clock PROPERTIES TIMEOUT 20)
        foreach(scenario backlog runway_pipe weather)
            add_test(NAME shadow_${SHADOW_DEVICE}_${scenario} COMMAND Python3::Interpreter -B
                "${PROJECT_SOURCE_DIR}/tests/shadows/${scenario}.py" "${SHADOW_FLIGHT_STREAM}"
                "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}")
            set_tests_properties(shadow_${SHADOW_DEVICE}_${scenario} PROPERTIES RUN_SERIAL TRUE TIMEOUT 90)
        endforeach()
    endif()
    if(SHADOW_DEVICE STREQUAL "vk" AND CMAKE_SYSTEM_NAME STREQUAL "Linux")
        find_program(SHADOW_XDOTOOL xdotool REQUIRED)
        find_program(SHADOW_XVFB Xvfb REQUIRED)
        find_program(SHADOW_XVFB_RUN xvfb-run REQUIRED)
        find_program(SHADOW_XAUTH xauth REQUIRED)
        add_test(NAME shadow_vk_pilot COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/pilot.py" "${CMAKE_COMMAND}"
            "${CMAKE_BINARY_DIR}" "$<CONFIG>" "${SHADOW_XDOTOOL}")
        set_tests_properties(shadow_vk_pilot PROPERTIES RUN_SERIAL TRUE TIMEOUT 90)
        add_test(NAME shadow_vk_window_pair COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/window_pair.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}")
        add_test(NAME shadow_vk_contact_pair COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/window_pair.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" flight-contact)
        add_test(NAME shadow_vk_low_pair COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/window_pair.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" flight-low)
        add_test(NAME shadow_vk_off_pair COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/window_pair.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" flight-off)
        add_test(NAME shadow_vk_club_pair COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/window_pair.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" club)
        set_tests_properties(shadow_vk_club_pair shadow_vk_off_pair shadow_vk_window_pair shadow_vk_contact_pair shadow_vk_low_pair
            PROPERTIES RUN_SERIAL TRUE TIMEOUT 90)
    endif()
    foreach(scenario flight runway damage)
        add_test(NAME shadow_${SHADOW_DEVICE}_${scenario} COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/${scenario}.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}")
        set_tests_properties(shadow_${SHADOW_DEVICE}_${scenario} PROPERTIES RUN_SERIAL TRUE TIMEOUT 90)
    endforeach()
    foreach(heading east west)
        add_test(NAME shadow_${SHADOW_DEVICE}_runway_${heading} COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/runway.py" "${SHADOW_FLIGHT_STREAM}"
            "$<TARGET_FILE:shadow_lab>" "${STIK_ASSET}" "${SHADOW_DEVICE}" "${heading}")
        set_tests_properties(shadow_${SHADOW_DEVICE}_runway_${heading} PROPERTIES RUN_SERIAL TRUE TIMEOUT 90)
    endforeach()
    if(APPLE OR CMAKE_SYSTEM_NAME STREQUAL "Linux")
        add_test(NAME shadow_${SHADOW_DEVICE}_relocate COMMAND Python3::Interpreter -B
            "${PROJECT_SOURCE_DIR}/tests/shadows/relocate.py" "${CMAKE_COMMAND}"
            "${CMAKE_BINARY_DIR}" "$<CONFIG>" "${SHADOW_DEVICE}" "$<BOOL:${SHADOW_BUILD_STIK_STREAM}>")
        set_tests_properties(shadow_${SHADOW_DEVICE}_relocate PROPERTIES RUN_SERIAL TRUE TIMEOUT 100)
    endif()
endif()
if(SHADOW_STIK_FIXTURE)
    device_case(stik stik)
    device_case(stik_stale stik stale "Stik camera mismatch")
    device_case(stik_color stik color "wrong Stik ground color")
    device_case(stik_wire stik wire "missing nose strut depth")
    device_case(stik_wheel stik wheel "Stik camera mismatch")
endif()
if(SHADOW_LANDING_FIXTURE)
    device_case(landing landing)
    device_case(landing_strut landing strut "missing nose strut depth")
endif()
foreach(mode off hard pcf split half undersized dark)
    device_case(${mode} ${mode})
endforeach()
device_case(allocation hard allocation "injected depth allocation refusal")
device_case(pipeline hard pipeline "injected missing pipeline")
device_case(readback hard readback "wrong surface or stale stamp")
device_case(actor_lost split omit "linear light mismatch")
device_case(flip hard flip "linear light mismatch")
device_case(depth hard depth "world depth mismatch")
device_case(section section)
device_case(section_flat section flat "receiver height mismatch")
device_case(section_frozen section frozen "receiver height mismatch")
device_case(cascade_zoom cascade-zoom)
device_case(cascade_border cascade-zoom border "zoom border outside layer")
device_case(cascade_radial cascade-zoom radial "zoom axial weight mismatch")
device_case(cascade_unmixed cascade-zoom unmixed "zoom visibility mismatch")
device_case(cascade_step cascade-zoom step "zoom axial weight mismatch")
device_case(cascade_split_lag cascade-zoom split-lag "zoom axial weight mismatch")
device_case(cascade_grid_lag cascade-zoom grid-lag "zoom far depth mismatch")
device_case(cascade cascade)
device_case(cascade_layer cascade layer "far cascade depth mismatch")
device_case(cascade_overlap cascade overlap "cascade weight mismatch")
device_case(sectors sectors)
device_case(sectors_tap sectors tap "sector missed blocker")
device_case(sectors_behind sectors behind "sector missed blocker")
device_case(horizon horizon)
device_case(horizon_tangent horizon tangent "grazing depth mismatch")
device_case(horizon_shading horizon shading "hard horizon mismatch")
device_case(horizon_centre horizon centre "disc horizon mismatch")
if(SHADOW_FLIGHT_STREAM)
    if(SHADOW_DEVICE STREQUAL "vk" AND CMAKE_SYSTEM_NAME STREQUAL "Linux")
        require_cases(shadow_vk_pilot shadow_vk_window_pair shadow_vk_contact_pair
            shadow_vk_low_pair shadow_vk_off_pair shadow_vk_club_pair)
    elseif(SHADOW_DEVICE STREQUAL "metal")
        require_cases(shadow_metal_color_pair shadow_metal_club_pair)
    endif()
endif()
