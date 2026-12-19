set(CMAKE_SYSTEM_NAME Generic)
set(CMAKE_SYSTEM_PROCESSOR arm)
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)

# Use the unpacked Windows tools first, or an existing installation on PATH.
set(tools "${CMAKE_CURRENT_LIST_DIR}/../.tools")
if(CMAKE_GENERATOR STREQUAL "Ninja")
    find_program(CMAKE_MAKE_PROGRAM ninja HINTS "${tools}/ninja" REQUIRED)
endif()
find_program(CMAKE_C_COMPILER arm-none-eabi-gcc HINTS "${tools}/arm/bin" REQUIRED)
set(CMAKE_ASM_COMPILER "${CMAKE_C_COMPILER}")
find_program(CMAKE_OBJCOPY arm-none-eabi-objcopy HINTS "${tools}/arm/bin" REQUIRED)
find_program(CMAKE_SIZE arm-none-eabi-size HINTS "${tools}/arm/bin" REQUIRED)
