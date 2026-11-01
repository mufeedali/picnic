cmake_minimum_required(VERSION 3.22)
project(picnic-tools VERSION 0.1.0 LANGUAGES CXX)

find_package(ECM 6.10 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Qml Quick QuickControls2 Widgets)
find_package(KF6 6.10 REQUIRED COMPONENTS CoreAddons DBusAddons I18n)
find_package(SDL3 REQUIRED CONFIG)

qt_policy(SET QTP0001 NEW)
qt_policy(SET QTP0004 NEW)

add_executable(picnic-tools main.cpp gamepad.cpp)

set_source_files_properties(qml/picnic/Leds.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

# qml/pocknix: pages over Pocknix's own tools (pocknix-ssh, pocknix-layer, ...).
# qml/picnic: what only Picnic has (stick LEDs). qml/common: shared by both.
qt_add_qml_module(picnic-tools
    URI org.picnic.tools
    VERSION 1.0
    SOURCES shell.h shell.cpp watcher.h watcher.cpp
    QML_FILES
        qml/Main.qml
        qml/common/LogPage.qml
        qml/common/Prompt.qml
        qml/pocknix/PocknixSection.qml
        qml/pocknix/StatusPage.qml
        qml/pocknix/RollbackPage.qml
        qml/pocknix/DefaultsPage.qml
        qml/pocknix/DesktopPage.qml
        qml/picnic/Leds.qml
        qml/picnic/PicnicSection.qml
        qml/picnic/StickLedsPage.qml
)

target_link_libraries(picnic-tools PRIVATE
    Qt::Core Qt::Gui Qt::Qml Qt::Quick Qt::QuickControls2 Qt::Widgets
    KF6::CoreAddons KF6::DBusAddons KF6::I18n KF6::I18nQml SDL3::SDL3)

install(TARGETS picnic-tools ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
install(FILES picnic-tools.desktop DESTINATION ${KDE_INSTALL_APPDIR})
