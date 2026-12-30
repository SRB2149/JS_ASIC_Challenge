cmake_minimum_required(VERSION 3.20)

project(byter LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# The SDK assembler.
add_executable(byter-asm
  sdk/asm/main.cpp
  sdk/asm/isa.cpp
)
target_include_directories(byter-asm PRIVATE sdk/asm)

enable_testing()
add_subdirectory(test)
