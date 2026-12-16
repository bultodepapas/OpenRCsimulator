add_executable(shadow_lab lab.mm ../stik_check.cpp)
set_target_properties(shadow_lab PROPERTIES OBJCXX_STANDARD 20 OBJCXX_STANDARD_REQUIRED ON OBJCXX_EXTENSIONS OFF)
target_compile_options(shadow_lab PRIVATE "$<$<COMPILE_LANGUAGE:OBJCXX>:-fobjc-arc>")
target_link_libraries(shadow_lab PRIVATE shadow_core "-framework Metal" "-framework AppKit" "-framework QuartzCore" "-framework CoreGraphics")
embed_shaders("${CMAKE_CURRENT_SOURCE_DIR}/lab.metal" "${CMAKE_CURRENT_SOURCE_DIR}/../horizon.inc"
              "${CMAKE_CURRENT_SOURCE_DIR}/../club.inc" "${CMAKE_CURRENT_SOURCE_DIR}/../zoom.inc")

option(SHADOW_RETINA "Use a fixed 2560x1600 diagnostic target on Metal" OFF)
if(SHADOW_RETINA)
    target_compile_definitions(shadow_lab PRIVATE SHADOW_RETINA)
endif()

option(SHADOW_METAL_TESTS "Run the offscreen Metal correctness fixture on Apple Silicon" OFF)
if(SHADOW_METAL_TESTS)
    include(../device_tests.cmake)
endif()
