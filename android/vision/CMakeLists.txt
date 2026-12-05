cmake_minimum_required(VERSION 3.22)
project(scene_vision LANGUAGES C CXX)

# Link to the exact ggml and llama shipped by Flutter. Keep the original mtmd
# ABI so llamadart's normal engine, cancellation and model lifecycle still apply.
file(SHA256 "${RUNTIME_DIR}/libmtmd.so" runtime_hash)
if(NOT runtime_hash STREQUAL "058b30812b9d9f2e0155907f04c4d35a0f4c310e1f4aa936b7c65b5787a8544e")
    message(FATAL_ERROR "Review the vision patch against the updated llamadart Android runtime")
endif()

include(FetchContent)
set(revision "171527522610996f5f0acf12334e185156ca8f44")
set(url "https://codeload.github.com/ggml-org/llama.cpp/tar.gz/${revision}")
if(EXISTS "${ARCHIVE_CACHE}")
    set(url "${ARCHIVE_CACHE}")
endif()
FetchContent_Declare(upstream URL "${url}"
    URL_HASH SHA256=00fe7d900aac2906edb7fee0a11c7255709f72c022ac1ba54a58984562eaf60c)
FetchContent_GetProperties(upstream)
if(NOT upstream_POPULATED)
    FetchContent_Populate(upstream)
endif()

set(mtmd_dir "${CMAKE_CURRENT_BINARY_DIR}/patched-mtmd")
file(COPY "${upstream_SOURCE_DIR}/tools/mtmd/" DESTINATION "${mtmd_dir}")
find_package(Git REQUIRED)
execute_process(COMMAND "${CMAKE_COMMAND}" -E env
    "GIT_CEILING_DIRECTORIES=${CMAKE_CURRENT_BINARY_DIR}"
    "${GIT_EXECUTABLE}" apply --no-index -p3 "${CMAKE_CURRENT_SOURCE_DIR}/minicpm-i8mm.patch"
    WORKING_DIRECTORY "${mtmd_dir}" COMMAND_ERROR_IS_FATAL ANY)

set(BUILD_SHARED_LIBS ON)
set(LLAMA_BUILD_TOOLS OFF)
set(LLAMA_VERSION_BASE 1.1.0)
set(LLAMA_VERSION_MAJOR 1)
set(MTMD_VIDEO OFF CACHE BOOL "" FORCE)
# The standalone vendor hash target normally inherits warning flags from llama.cpp.
function(llama_add_compile_flags)
endfunction()
foreach(name ggml-base ggml llama)
    add_library(${name} SHARED IMPORTED GLOBAL)
    set_target_properties(${name} PROPERTIES IMPORTED_LOCATION "${RUNTIME_DIR}/lib${name}.so"
        INTERFACE_INCLUDE_DIRECTORIES "${upstream_SOURCE_DIR}/include;${upstream_SOURCE_DIR}/ggml/include")
endforeach()
add_subdirectory("${upstream_SOURCE_DIR}/vendor" vendor)
add_subdirectory("${mtmd_dir}" mtmd)
target_include_directories(mtmd PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}")
target_link_libraries(mtmd PRIVATE ggml-base)
set_target_properties(mtmd PROPERTIES SOVERSION "" VERSION "")
