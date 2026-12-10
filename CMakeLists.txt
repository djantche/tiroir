cmake_minimum_required(VERSION 3.21)
project(tiroir LANGUAGES CXX)

# Tiroir is packaged into /usr, and a build that names no prefix (bin/build,
# the Arch package) has always looked for its plugins there.
if(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
  set(CMAKE_INSTALL_PREFIX /usr CACHE PATH "Install prefix" FORCE)
endif()
include(GNUInstallDirs)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

# The tests are built unless -DBUILD_TESTING=OFF, which a package can pass
# to build Tiroir alone, without Qt Test.
option(BUILD_TESTING "Build the tests" ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Network Qml Quick QuickControls2 DBus Concurrent)
# On Qt 6.10+, Qt6Gui no longer auto-loads Qt6::GuiPrivate; request it
# explicitly so Wayland xdg-foreign-v2 support stays enabled.
set(QT_NO_PRIVATE_MODULE_WARNING ON)
find_package(Qt6 QUIET OPTIONAL_COMPONENTS GuiPrivate)
if(BUILD_TESTING)
  find_package(Qt6 REQUIRED COMPONENTS Test)
endif()
find_package(PkgConfig REQUIRED)
pkg_check_modules(GIO REQUIRED IMPORTED_TARGET gio-2.0 gio-unix-2.0)
pkg_check_modules(FONTCONFIG REQUIRED IMPORTED_TARGET fontconfig)
# yazi's keymap.toml and yazi.toml.
pkg_check_modules(TOMLPP REQUIRED IMPORTED_TARGET tomlplusplus)
pkg_check_modules(WAYLAND_CLIENT IMPORTED_TARGET wayland-client)
find_package(ZLIB REQUIRED)

# Everything but main.cpp, shared by the app and the tests, so a new source
# file in src/ needs no line here.
file(GLOB tiroir_sources CONFIGURE_DEPENDS src/*.cpp src/*.h)
list(REMOVE_ITEM tiroir_sources ${CMAKE_SOURCE_DIR}/src/main.cpp)
add_library(tiroir_core STATIC ${tiroir_sources})
target_include_directories(tiroir_core PUBLIC src)
target_link_libraries(tiroir_core PUBLIC
  Qt6::Core Qt6::Gui Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus Qt6::Concurrent
  PkgConfig::GIO PkgConfig::FONTCONFIG PkgConfig::TOMLPP ZLIB::ZLIB)
if(WAYLAND_CLIENT_FOUND AND TARGET Qt6::GuiPrivate)
  target_link_libraries(tiroir_core PUBLIC Qt6::GuiPrivate PkgConfig::WAYLAND_CLIENT)
  target_compile_definitions(tiroir_core PRIVATE TIROIR_WAYLAND_FOREIGN=1)
  message(STATUS "Wayland xdg-foreign-v2 transient-parent support: enabled")
elseif(WAYLAND_CLIENT_FOUND)
  message(WARNING "wayland-client found but Qt6::GuiPrivate missing; Wayland xdg-foreign-v2 transient parents disabled")
else()
  message(STATUS "Wayland xdg-foreign-v2 transient-parent support: disabled")
endif()
target_compile_options(tiroir_core PUBLIC -Wall -Wextra)

# Precompile Tiroir's QML and JS with qmlcachegen so cold start loads compiled
# bytecode/C++ from the binary instead of parsing QML on launch. Optional
# preview viewers (QtQuick.Pdf, QtMultimedia) stay uncompiled resources so
# builds without optional Qt modules still succeed.
file(GLOB tiroir_qml_files CONFIGURE_DEPENDS src/*.qml src/*.js)
set(tiroir_optional_qml
  ${CMAKE_SOURCE_DIR}/src/PdfPreview.qml
  ${CMAKE_SOURCE_DIR}/src/MediaPreview.qml
)
list(REMOVE_ITEM tiroir_qml_files ${tiroir_optional_qml})
foreach(f IN LISTS tiroir_qml_files tiroir_optional_qml)
  get_filename_component(name "${f}" NAME)
  set_source_files_properties("${f}" PROPERTIES QT_RESOURCE_ALIAS "${name}")
endforeach()
qt_add_qml_module(tiroir_core
  URI TiroirUI
  VERSION 1.0
  RESOURCE_PREFIX /
  OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/TiroirUI"
  NO_PLUGIN
  QML_FILES ${tiroir_qml_files}
  RESOURCES ${tiroir_optional_qml}
)

file(GLOB tiroir_i18n_files CONFIGURE_DEPENDS src/i18n/*.json)
qt_add_resources(tiroir_core "tiroir_assets"
  PREFIX "/"
  BASE src
  FILES src/omarchy.svg src/keymap-default.toml src/keymap-tiroir.toml src/yazi-default.toml ${tiroir_i18n_files}
)

add_executable(tiroir src/main.cpp)
target_link_libraries(tiroir PRIVATE tiroir_core)

# Where an installed Tiroir finds its bundled plugins: /usr/share/tiroir/plugins
# for the usual -DCMAKE_INSTALL_PREFIX=/usr.
target_compile_definitions(tiroir_core PRIVATE
  TIROIR_PACKAGED_PLUGINS="${CMAKE_INSTALL_FULL_DATADIR}/tiroir/plugins")

if(BUILD_TESTING)
  # The tests compile the same sources, run offscreen, and read the QML they
  # check straight from src/, or whole windows from the resources.
  enable_testing()

  function(tiroir_add_test)
    cmake_parse_arguments(ARG "" "NAME" "SOURCES" ${ARGN})
    add_executable(${ARG_NAME} ${ARG_SOURCES} tests/test_helpers.h)
    target_link_libraries(${ARG_NAME} PRIVATE tiroir_core Qt6::Test)
    # Keep tiroir_core/tiroir at Release -O3 while compiling test harnesses at -O1
    # for fast parallel builds.
    target_compile_options(${ARG_NAME} PRIVATE $<$<NOT:$<CONFIG:Debug>>:-O1>)
    # The bundled plugins, which the tests run against stubs.
    target_compile_definitions(${ARG_NAME} PRIVATE TIROIR_PLUGINS="${CMAKE_SOURCE_DIR}/plugins")
    add_test(NAME ${ARG_NAME} COMMAND ${ARG_NAME})
    set_tests_properties(${ARG_NAME} PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)
  endfunction()

  tiroir_add_test(NAME test_fileops SOURCES tests/test_fileops.cpp)
  tiroir_add_test(NAME test_ui SOURCES tests/test_ui.cpp)
  tiroir_add_test(NAME test_media SOURCES tests/test_media.cpp)
  tiroir_add_test(NAME test_places_disks SOURCES tests/test_places_disks.cpp)
  tiroir_add_test(NAME test_plugins SOURCES tests/test_plugins.cpp)
  tiroir_add_test(NAME test_theme_chooser SOURCES tests/test_theme_chooser.cpp)
  add_dependencies(test_theme_chooser tiroir)
  tiroir_add_test(NAME test_i18n SOURCES tests/test_i18n.cpp)
  tiroir_add_test(NAME test_keys SOURCES tests/test_keys.cpp)
endif()

# `cmake --install build` (with DESTDIR for a package) puts Tiroir where a
# package does, so a packager needs no list of files of their own. Tests stay
# out of it.
install(TARGETS tiroir RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES share/tiroir.desktop share/tiroir-chooser.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
# Other apps' Open and Save dialogs: `tiroir chooser` is an xdg-desktop-portal
# FileChooser backend, which D-Bus starts on demand.
install(FILES share/tiroir.portal DESTINATION ${CMAKE_INSTALL_DATADIR}/xdg-desktop-portal/portals)
# D-Bus starts the chooser and FileManager1 by their full path, so it's the
# one this install puts tiroir at, not the /usr/bin the source names.
foreach(service org.freedesktop.impl.portal.desktop.tiroir.service org.omarchy.tiroir.FileManager1.service)
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/share/${service}")
  file(READ "share/${service}" service_body)
  string(REPLACE "/usr/bin/tiroir" "${CMAKE_INSTALL_FULL_BINDIR}/tiroir" service_body "${service_body}")
  file(WRITE "${CMAKE_BINARY_DIR}/${service}" "${service_body}")
  install(FILES "${CMAKE_BINARY_DIR}/${service}" DESTINATION ${CMAKE_INSTALL_DATADIR}/dbus-1/services)
endforeach()
install(FILES share/tiroir.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
install(FILES LICENSE DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/tiroir)
install(FILES README.md docs/plugins.md DESTINATION ${CMAKE_INSTALL_DOCDIR})
# The bundled plugins keep their modes, so their commands stay executable.
install(DIRECTORY plugins DESTINATION ${CMAKE_INSTALL_DATADIR}/tiroir USE_SOURCE_PERMISSIONS)
