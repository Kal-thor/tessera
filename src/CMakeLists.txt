# KDE calendars (Akonadi) for the calendar tile. Optional: without it the choice is shown
# disabled. Linked into tessera-providers only (out of process), never into plasmashell.
option(TESSERA_WITH_AKONADI "Calendar tile: KDE calendars through Akonadi (needs akonadi-calendar)" ON)
if(TESSERA_WITH_AKONADI)
    find_package(KPim6AkonadiCalendar CONFIG QUIET)
    find_package(KPim6Akonadi CONFIG QUIET)
    if(KPim6AkonadiCalendar_FOUND AND KPim6Akonadi_FOUND)
        set(TESSERA_HAVE_AKONADI ON)
        message(STATUS "Calendar tile: KDE calendars (Akonadi) enabled")
    else()
        message(STATUS "Calendar tile: akonadi-calendar not found, KDE calendars disabled")
    endif()
endif()
configure_file(tessera-config.h.in ${CMAKE_CURRENT_BINARY_DIR}/tessera-config.h)

# Core: no Plasma / QML deps, unit-tested headless.
add_library(tesseracore STATIC
    core/sectionkey.cpp
    core/snapmath.cpp
    core/layoutdocument.cpp
    core/tilelayout.cpp
    core/feedvalidator.cpp
    core/calendarsource.cpp
    core/ctlargs.cpp
    core/recentagents.cpp
    core/badgestore.cpp
    core/kickofffavorites.cpp
    core/activitylayouts.cpp
    core/backup.cpp
    core/starterlayout.cpp
    core/livetileaction.cpp
    core/appcategories.cpp
)
target_include_directories(tesseracore PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/core)
target_link_libraries(tesseracore PUBLIC Qt6::Core ICU::uc ICU::i18n PRIVATE KF6::I18n)
# user-facing messages (backup errors) share the widget's translation domain
target_compile_definitions(tesseracore PRIVATE TRANSLATION_DOMAIN="plasma_applet_${TESSERA_PLUGIN_ID}")
set_target_properties(tesseracore PROPERTIES POSITION_INDEPENDENT_CODE ON)

ecm_add_qml_module(tesseranative URI "Tessera.Native" VERSION 1.0 GENERATE_PLUGIN_SOURCE)

target_sources(tesseranative PRIVATE
    native.cpp
    platform/appsmodel.cpp
    platform/mostusedmodel.cpp
    platform/searchmodel.cpp
    platform/launcher.cpp
    platform/desktopid.cpp
    platform/session.cpp
    platform/userinfo.cpp
    platform/popupframe.cpp
    platform/placessource.cpp
    platform/fileusagemodel.cpp
    platform/apprecentfiles.cpp
    platform/launcherbadges.cpp
    platform/kickofffavoritesreader.cpp
    platform/activitylayoutsource.cpp
    services/popupsizer.cpp
    services/statestore.cpp
    services/layoutstore.cpp
    services/tilemodel.cpp
    services/livetilestore.cpp
    services/livetiles.cpp
    services/pinservice.cpp
    services/backupfile.cpp
    services/savedlayouts.cpp
    platform/metakey.cpp
    platform/metakeys.cpp
)
target_include_directories(tesseranative PRIVATE ${CMAKE_CURRENT_SOURCE_DIR} ${CMAKE_CURRENT_SOURCE_DIR}/platform ${CMAKE_CURRENT_SOURCE_DIR}/services ${CMAKE_CURRENT_BINARY_DIR})
target_link_libraries(tesseranative PRIVATE
    tesseracore
    Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::Concurrent Qt6::DBus
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::KIOGui KF6::KIOFileWidgets KF6::Service KF6::Runner KF6::JobWidgets KF6::WindowSystem KF6::GlobalAccel
    Plasma::Activities Plasma::ActivitiesStats Plasma::Plasma
    PW::KWorkspace
)
target_compile_definitions(tesseranative PRIVATE TRANSLATION_DOMAIN="plasma_applet_${TESSERA_PLUGIN_ID}")

ecm_finalize_qml_module(tesseranative DESTINATION ${KDE_INSTALL_QMLDIR})

# Providers: a separate user process for live tiles that need the network or other
# services (weather, media). Nothing here runs inside plasmashell.
find_package(Qt6 REQUIRED COMPONENTS Network)
find_package(KF6CalendarCore REQUIRED)     # reads calendar links and .ics files
add_library(tesseraproviders STATIC
    providers/weather.cpp
    providers/media.cpp
    providers/calendar.cpp
)
target_include_directories(tesseraproviders PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/providers ${CMAKE_CURRENT_BINARY_DIR})
target_link_libraries(tesseraproviders PUBLIC tesseracore Qt6::Core Qt6::Network Qt6::DBus KF6::CalendarCore)
target_link_libraries(tesseraproviders PRIVATE KF6::I18n)
# tile text (weather, calendar, media) shares the widget's translation domain
target_compile_definitions(tesseraproviders PRIVATE TRANSLATION_DOMAIN="plasma_applet_${TESSERA_PLUGIN_ID}")
target_sources(tesseraproviders PRIVATE providers/providers.cpp)
if(TESSERA_HAVE_AKONADI)
    target_sources(tesseraproviders PRIVATE providers/akonadicalendars.cpp)
    target_link_libraries(tesseraproviders PUBLIC KPim6::AkonadiCalendar KPim6::AkonadiCore)
endif()

add_executable(tessera-providers providers/main.cpp)
target_link_libraries(tessera-providers PRIVATE tesseraproviders)
install(TARGETS tessera-providers ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# D-Bus activation: Tessera asks the bus for the service; the bus starts this program.
set(TESSERA_PROVIDERS_EXEC "${KDE_INSTALL_FULL_BINDIR}/tessera-providers")
configure_file(providers/io.github.kal_thor.Tessera.Providers.service.in ${CMAKE_CURRENT_BINARY_DIR}/io.github.kal_thor.Tessera.Providers.service @ONLY)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/io.github.kal_thor.Tessera.Providers.service DESTINATION ${KDE_INSTALL_DBUSSERVICEDIR})

# tessera-ctl: pin from scripts and the file-manager/desktop right-click menu; feed live tiles.
add_executable(tessera-ctl ctl/main.cpp)
target_link_libraries(tessera-ctl PRIVATE tesseracore Qt6::Core Qt6::DBus)
install(TARGETS tessera-ctl ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# "Pin to Start" in Dolphin and on the desktop (KIO service menu; user-installed ones must be executable)
install(FILES ctl/tessera-pin.desktop DESTINATION ${KDE_INSTALL_DATADIR}/kio/servicemenus
        PERMISSIONS OWNER_READ OWNER_WRITE OWNER_EXECUTE GROUP_READ GROUP_EXECUTE WORLD_READ WORLD_EXECUTE)
