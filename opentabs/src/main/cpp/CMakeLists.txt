cmake_minimum_required(VERSION 3.20)
project(opentabs_prism LANGUAGES CXX)

add_library(opentabs_prism SHARED PrismSurface.cpp)
target_compile_features(opentabs_prism PRIVATE cxx_std_17)
target_link_libraries(opentabs_prism PRIVATE libace_napi.z.so libnative_window.so libEGL.so libGLESv3.so)
