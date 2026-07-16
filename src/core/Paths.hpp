#pragma once

#include <filesystem>
#include <string>

namespace ocs {

namespace fs = std::filesystem;

struct Paths {
    static fs::path home();
    static fs::path opencodeLive();
    static fs::path switcherRoot();
    static fs::path profilesRoot();
    static fs::path stateFile();
    static fs::path trashRoot();
    static std::string expandUser(std::string_view path);
};

} // namespace ocs
