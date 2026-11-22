include(ECMAddTests)
ecm_add_tests(core/tst_snapmath.cpp core/tst_sectionkey.cpp core/tst_layoutdocument.cpp core/tst_feedvalidator.cpp core/tst_ctlargs.cpp core/tst_backup.cpp core/tst_badges.cpp core/tst_kickofffavorites.cpp core/tst_activitylayouts.cpp core/tst_livetileaction.cpp core/tst_appcategories.cpp LINK_LIBRARIES tesseracore Qt6::Test)

# Resolving dropped .desktop files to app ids (real KService data).
ecm_add_test(platform/tst_desktopid.cpp ${CMAKE_SOURCE_DIR}/src/platform/desktopid.cpp
    TEST_NAME tst_desktopid LINK_LIBRARIES Qt6::Test KF6::Service)
target_include_directories(tst_desktopid PRIVATE ${CMAKE_SOURCE_DIR}/src/platform)

# Test the actual QML components against the native module from this build.
find_program(TESSERA_QMLTESTRUNNER NAMES qmltestrunner PATHS /usr/lib/qt6/bin NO_DEFAULT_PATH)
if(TESSERA_QMLTESTRUNNER)
    add_test(NAME tst_qml_ui COMMAND ${TESSERA_QMLTESTRUNNER}
        -import ${CMAKE_BINARY_DIR}/bin -input ${CMAKE_CURRENT_SOURCE_DIR}/qml)
    set_tests_properties(tst_qml_ui PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")
endif()


# Live tile store (folder, rate limit, expiry, built-in clock).
ecm_add_test(services/tst_livetilestore.cpp ${CMAKE_SOURCE_DIR}/src/services/livetilestore.cpp
    TEST_NAME tst_livetilestore LINK_LIBRARIES tesseracore Qt6::Test)
target_include_directories(tst_livetilestore PRIVATE ${CMAKE_SOURCE_DIR}/src/services)

# Providers (weather, media): pure parts with fixtures, no network.
ecm_add_test(providers/tst_weather.cpp TEST_NAME tst_weather LINK_LIBRARIES tesseraproviders Qt6::Test)
ecm_add_test(providers/tst_media.cpp TEST_NAME tst_media LINK_LIBRARIES tesseraproviders Qt6::Test)
ecm_add_test(providers/tst_calendar.cpp TEST_NAME tst_calendar LINK_LIBRARIES tesseraproviders Qt6::Test)
ecm_add_test(platform/tst_popupframe.cpp ${CMAKE_SOURCE_DIR}/src/platform/popupframe.cpp
    TEST_NAME tst_popupframe LINK_LIBRARIES Qt6::Quick Qt6::Test KF6::WindowSystem Plasma::Plasma)
target_include_directories(tst_popupframe PRIVATE ${CMAKE_SOURCE_DIR}/src/platform)

# Places panel: KFilePlacesModel wrapper and recent/frequent files (test-mode XDG dirs).
ecm_add_test(platform/tst_placessource.cpp ${CMAKE_SOURCE_DIR}/src/platform/placessource.cpp ${CMAKE_SOURCE_DIR}/src/platform/fileusagemodel.cpp
    TEST_NAME tst_placessource LINK_LIBRARIES Qt6::Widgets Qt6::Qml Qt6::Test KF6::KIOFileWidgets KF6::KIOGui Plasma::ActivitiesStats)
target_include_directories(tst_placessource PRIVATE ${CMAKE_SOURCE_DIR}/src/platform)

# Layout store: first-run starter, damaged files, whole-layout replace (test-mode XDG dirs).
ecm_add_test(services/tst_layoutstore.cpp ${CMAKE_SOURCE_DIR}/src/services/layoutstore.cpp
    TEST_NAME tst_layoutstore LINK_LIBRARIES tesseracore Qt6::Concurrent Qt6::Test)
target_include_directories(tst_layoutstore PRIVATE ${CMAKE_SOURCE_DIR}/src/services)

ecm_add_test(platform/tst_metakeys.cpp ${CMAKE_SOURCE_DIR}/src/platform/metakeys.cpp
    TEST_NAME tst_metakeys LINK_LIBRARIES Qt6::Gui Qt6::Test)
target_include_directories(tst_metakeys PRIVATE ${CMAKE_SOURCE_DIR}/src/platform)

# Named saved layouts (test-mode XDG dirs).
ecm_add_test(services/tst_savedlayouts.cpp ${CMAKE_SOURCE_DIR}/src/services/savedlayouts.cpp
    TEST_NAME tst_savedlayouts LINK_LIBRARIES tesseracore Qt6::Test KF6::I18n)
target_include_directories(tst_savedlayouts PRIVATE ${CMAKE_SOURCE_DIR}/src/services ${CMAKE_SOURCE_DIR}/src/core)
