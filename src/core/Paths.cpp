#include "core/Paths.hpp"

#include <cstdlib>

namespace ocs {

fs::path Paths::home() {
    if (const char* h = std::getenv("HOME"); h && *h)
        return fs::path{h};
    return fs::path{"/"};
}

fs::path Paths::opencodeLive() {
    if (const char* xdg = std::getenv("XDG_CONFIG_HOME"); xdg && *xdg)
        return fs::path{xdg} / "opencode";
    return home() / ".config" / "opencode";
}

fs::path Paths::switcherRoot() {
    if (const char* xdg = std::getenv("XDG_CONFIG_HOME"); xdg && *xdg)
        return fs::path{xdg} / "opencode-switcher";
    return home() / ".config" / "opencode-switcher";
}

fs::path Paths::profilesRoot() {
    return switcherRoot() / "profiles";
}

fs::path Paths::stateFile() {
    return switcherRoot() / "state.json";
}

fs::path Paths::trashRoot() {
    return switcherRoot() / "trash";
}

std::string Paths::expandUser(std::string_view path) {
    if (path.empty())
        return {};
    if (path.front() == '~')
        return (home() / path.substr(1)).string();
    return std::string{path};
}

} // namespace ocs
