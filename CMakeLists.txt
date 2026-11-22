cmake_minimum_required(VERSION 3.22)
project(tessera VERSION 0.1.0 LANGUAGES CXX)

# Single source of truth for the applet id. Change before release
# (also used for the D-Bus name). See docs/ARCHITECTURE.md.
set(TESSERA_PLUGIN_ID "io.github.kal_thor.tessera" CACHE STRING "Plasma applet id")
# Bumped whenever the QML <-> native contract changes; the QML package refuses
# to run against a different major and shows install instructions instead.
set(TESSERA_NATIVE_API 1)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(QT_MIN_VERSION "6.8.0")
set(KF_MIN_VERSION "6.10.0")

find_package(ECM ${KF_MIN_VERSION} REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})

include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)
include(ECMQmlModule)
include(FeatureSummary)

find_package(Qt6 ${QT_MIN_VERSION} REQUIRED COMPONENTS Core Gui Widgets Qml Quick DBus Concurrent Test)
find_package(KF6 ${KF_MIN_VERSION} REQUIRED COMPONENTS
    CoreAddons Config I18n KIO Service Runner JobWidgets WindowSystem GlobalAccel)
find_package(Plasma REQUIRED)
find_package(PlasmaActivities REQUIRED)
find_package(PlasmaActivitiesStats REQUIRED)
find_package(LibKWorkspace REQUIRED)
find_package(ICU REQUIRED COMPONENTS uc i18n)

option(BUILD_TESTING "Build tests" ON)

add_subdirectory(src)

# Translations: po/<lang>/plasma_applet_<id>.po → <locale>/<lang>/LC_MESSAGES/plasma_applet_<id>.mo
# (the domain Plasma uses for the widget's QML, and the native module's TRANSLATION_DOMAIN)
if(EXISTS ${CMAKE_CURRENT_SOURCE_DIR}/po)
    ki18n_install(po)
endif()

plasma_install_package(package ${TESSERA_PLUGIN_ID})
# app icon (widget explorer, settings, store): the default panel icon
install(FILES package/contents/icons/tessera-flip.svg DESTINATION ${KDE_INSTALL_ICONDIR}/hicolor/scalable/apps RENAME ${TESSERA_PLUGIN_ID}.svg)

if(BUILD_TESTING)
    enable_testing()
    add_subdirectory(tests)
endif()

feature_summary(WHAT ALL INCLUDE_QUIET_PACKAGES FATAL_ON_MISSING_REQUIRED_PACKAGES)
