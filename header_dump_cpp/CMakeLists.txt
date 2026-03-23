cmake_minimum_required(VERSION 3.16)
project(fn_dump C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(LLVM REQUIRED CONFIG)
find_package(Clang REQUIRED CONFIG)

message(STATUS "Found LLVM ${LLVM_PACKAGE_VERSION}")
message(STATUS "LLVM_DIR = ${LLVM_DIR}")
message(STATUS "Clang_DIR = ${Clang_DIR}")

add_executable(fn_dump fn_dump.cpp)

target_include_directories(fn_dump PRIVATE
  ${LLVM_INCLUDE_DIRS}
  ${CLANG_INCLUDE_DIRS}
)

target_compile_definitions(fn_dump PRIVATE
  ${LLVM_DEFINITIONS}
)

# Preferred if available on your system:
if(TARGET clang-cpp)
  target_link_libraries(fn_dump PRIVATE clang-cpp)
else()
  # Fallback to imported component targets when packaged separately.
  target_link_libraries(fn_dump PRIVATE
    clangTooling
    clangFrontend
    clangAST
    clangLex
    clangBasic
  )
endif()

# LLVM support lib is often still needed explicitly.
if(TARGET LLVMSupport)
  target_link_libraries(fn_dump PRIVATE LLVMSupport)
endif()
