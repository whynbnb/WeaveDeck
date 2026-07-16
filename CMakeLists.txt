cmake_minimum_required(VERSION 3.21)
project(OpenCodeSwitcher VERSION 1.0.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(Qt6 6.5 REQUIRED COMPONENTS Core Gui Qml Quick QuickControls2)

qt_standard_project_setup(REQUIRES 6.5)
qt_policy(SET QTP0004 NEW)

qt_add_executable(OpenCodeSwitcher
    src/main.cpp
    src/core/Paths.cpp
    src/core/ConfigParser.cpp
    src/core/ProfileManager.cpp
    src/core/AppController.cpp
)

set_source_files_properties(src/ui/Theme.qml PROPERTIES
    QT_QML_SINGLETON_TYPE TRUE
)

qt_add_qml_module(OpenCodeSwitcher
    URI OpenCodeSwitcher
    VERSION 1.0
    QML_FILES
        src/ui/Main.qml
        src/ui/Theme.qml
        src/ui/components/AppButton.qml
        src/ui/components/AppTextField.qml
        src/ui/components/ModalDialog.qml
        src/ui/components/ModeToggle.qml
        src/ui/components/CodeEditor.qml
        src/ui/components/FieldLabel.qml
        src/ui/components/ToolTipLike.qml
        src/ui/components/GeneralEditor.qml
        src/ui/components/ProviderEditor.qml
        src/ui/components/McpEditor.qml
        src/ui/components/ProfileCard.qml
        src/ui/components/SideBar.qml
        src/ui/components/DetailPanel.qml
        src/ui/components/Toast.qml
        src/ui/components/EmptyState.qml
)

target_include_directories(OpenCodeSwitcher PRIVATE src)

target_link_libraries(OpenCodeSwitcher PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Qml
    Qt6::Quick
    Qt6::QuickControls2
)

if(APPLE)
    set_target_properties(OpenCodeSwitcher PROPERTIES
        MACOSX_BUNDLE TRUE
        MACOSX_BUNDLE_BUNDLE_NAME "OpenCode Switcher"
        MACOSX_BUNDLE_GUI_IDENTIFIER "ai.opencode.switcher"
        MACOSX_BUNDLE_BUNDLE_VERSION ${PROJECT_VERSION}
        MACOSX_BUNDLE_SHORT_VERSION_STRING ${PROJECT_VERSION}
    )
endif()

install(TARGETS OpenCodeSwitcher BUNDLE DESTINATION . RUNTIME DESTINATION bin)
