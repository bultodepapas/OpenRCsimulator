# An unavailable target, driver failure or unrelated startup error must not
# count as a successful injected fault. Check diagnostics as well as status.
if(FAULT)
    set(arg "--fault=${FAULT}")
    set(code 1)
    set(marker "FAIL ${EXPECT}")
else()
    set(code 0)
    set(marker "PASS 19 submissions")
    if(MODE STREQUAL "landing")
        set(marker "PASS 24 submissions")
    elseif(MODE STREQUAL "sectors")
        set(marker "PASS 32 submissions")
    endif()
endif()
if(DEVICE STREQUAL "metal")
    set(ENV{MTL_DEBUG_LAYER} 1)
endif()
execute_process(COMMAND "${PROGRAM}" "${TAPE}" "${MODE}" ${arg}
    RESULT_VARIABLE result OUTPUT_VARIABLE output ERROR_VARIABLE errors)
message("${output}${errors}")
if(DEVICE STREQUAL "metal" AND
   (NOT errors MATCHES "Metal API Validation Enabled" OR errors MATCHES "Metal Validation|MTLDebug|[Ee]rror:|[Ww]arning:"))
    message(FATAL_ERROR "Missing or unclean Metal API validation")
endif()
if(NOT "${result}" STREQUAL "${code}" OR NOT "${output}${errors}" MATCHES "${marker}"
   OR "${output}${errors}" MATCHES "Validation Error|VUID-|SYNC-HAZARD|[Uu]navailable|UNAVAILABLE")
    message(FATAL_ERROR "Expected exit ${code} and '${marker}', got exit ${result}")
endif()
