add_executable(shadow_tests shadow_tests.cpp)
target_link_libraries(shadow_tests PRIVATE scene_v1)
if(MSVC)
    target_compile_options(shadow_tests PRIVATE /fp:strict)
else()
    target_compile_options(shadow_tests PRIVATE -fno-fast-math -ffp-contract=off)
endif()

add_test(NAME section_writer COMMAND shadow_tests sections "${CMAKE_BINARY_DIR}/section.bin")
set_tests_properties(section_writer PROPERTIES FIXTURES_SETUP section_tape)
add_test(NAME section_rays COMMAND shadow_tests section_rays "${CMAKE_BINARY_DIR}/section.bin")
set_tests_properties(section_rays PROPERTIES FIXTURES_REQUIRED section_tape)
if(SHADOW_DEVICE STREQUAL "metal" AND SHADOW_RETINA)
    target_compile_definitions(shadow_tests PRIVATE SHADOW_RETINA)
endif()
set(tape "${CMAKE_BINARY_DIR}/shelter.bin")
add_test(NAME shelter_writer COMMAND shadow_tests write "${tape}")
set_tests_properties(shelter_writer PROPERTIES FIXTURES_SETUP shelter_tape)
foreach(test hits round_trip fault)
    add_test(NAME shelter_${test} COMMAND shadow_tests ${test} "${tape}")
    set_tests_properties(shelter_${test} PROPERTIES FIXTURES_REQUIRED shelter_tape)
endforeach()

find_package(Python3 3.9 REQUIRED COMPONENTS Interpreter)
add_test(NAME shelter_admission COMMAND Python3::Interpreter "${CMAKE_CURRENT_SOURCE_DIR}/admission.py"
    "$<TARGET_FILE:shadow_tests>" "${tape}")
set_tests_properties(shelter_admission PROPERTIES FIXTURES_REQUIRED shelter_tape)
foreach(id M01 M02 M03 M04 M05 M06 M07 M08 M09 M10 M11 M12 M13 M14 M15 M16 M17)
    add_test(NAME shadow_${id} COMMAND Python3::Interpreter "${CMAKE_CURRENT_SOURCE_DIR}/math_vectors.py"
        "$<TARGET_FILE:shadow_tests>" "${PROJECT_SOURCE_DIR}/../research/native-shadows/math-vectors.json" ${id})
endforeach()

add_test(NAME shadow_math_admission COMMAND Python3::Interpreter -B "${CMAKE_CURRENT_SOURCE_DIR}/math_admission.py"
    "$<TARGET_FILE:shadow_tests>" "${PROJECT_SOURCE_DIR}/../research/native-shadows/math-vectors.json")

set(SHADOW_STIK_FIXTURE "" CACHE FILEPATH "Optional stock Stik comparison binary from export_stik_fixture.gd")
if(SHADOW_STIK_FIXTURE)
    if(NOT EXISTS "${SHADOW_STIK_FIXTURE}")
        message(FATAL_ERROR "Missing SHADOW_STIK_FIXTURE: ${SHADOW_STIK_FIXTURE}")
    endif()
    add_test(NAME stik_positions COMMAND shadow_tests stik "${SHADOW_STIK_FIXTURE}")
    add_test(NAME stik_admission COMMAND Python3::Interpreter "${CMAKE_CURRENT_SOURCE_DIR}/stik_admission.py"
        "$<TARGET_FILE:shadow_tests>" "${SHADOW_STIK_FIXTURE}")
endif()

set(SHADOW_LANDING_FIXTURE "" CACHE FILEPATH "Optional native landing comparison binary")
if(SHADOW_LANDING_FIXTURE)
    if(NOT EXISTS "${SHADOW_LANDING_FIXTURE}")
        message(FATAL_ERROR "Missing SHADOW_LANDING_FIXTURE: ${SHADOW_LANDING_FIXTURE}")
    endif()
    add_test(NAME landing_admission COMMAND Python3::Interpreter "${CMAKE_CURRENT_SOURCE_DIR}/stik_admission.py"
        "$<TARGET_FILE:shadow_tests>" "${SHADOW_LANDING_FIXTURE}" landing)
    add_test(NAME landing_positions COMMAND shadow_tests landing "${SHADOW_LANDING_FIXTURE}")
endif()

add_executable(shadow_handoff handoff.cpp)
target_link_libraries(shadow_handoff PRIVATE scene_v1)
add_test(NAME shadow_handoff COMMAND shadow_handoff)

add_executable(shadow_pair_stats pair_stats.cpp)
add_test(NAME shadow_pair_admission COMMAND Python3::Interpreter -B
    "${PROJECT_SOURCE_DIR}/../tools/shadows/test_native_pairs.py" "$<TARGET_FILE:shadow_pair_stats>")

add_executable(shadow_mesh mesh.cpp)
target_link_libraries(shadow_mesh PRIVATE shadow_cook)
add_test(NAME shadow_mesh_admission COMMAND shadow_mesh)
add_test(NAME shadow_mesh_limits COMMAND shadow_mesh limits)

set(SHADOW_SESSION_TRACE "" CACHE FILEPATH "Optional ONE-4d passive receipts.json from observe_session.gd")
if(SHADOW_SESSION_TRACE)
    if(NOT EXISTS "${SHADOW_SESSION_TRACE}")
        message(FATAL_ERROR "Missing SHADOW_SESSION_TRACE: ${SHADOW_SESSION_TRACE}")
    endif()
    add_executable(shadow_session session_trace.cpp)
    target_link_libraries(shadow_session PRIVATE scene_v1)
    add_test(NAME shadow_session COMMAND Python3::Interpreter -B
        "${CMAKE_CURRENT_SOURCE_DIR}/session_trace.py" "$<TARGET_FILE:shadow_session>" "${SHADOW_SESSION_TRACE}")
endif()

add_executable(shadow_cascades cascades.cpp)
target_link_libraries(shadow_cascades PRIVATE shadow_core)
add_test(NAME shadow_cascades COMMAND shadow_cascades)
