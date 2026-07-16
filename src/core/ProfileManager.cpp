#include "core/ProfileManager.hpp"
#include "core/Paths.hpp"

#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>
#include <QUrl>
#include <QUuid>

#include <algorithm>
#include <system_error>

namespace ocs {
namespace {

constexpr auto kMetaFile = "profile.json";
constexpr auto kLiveLink = ".live";

bool isManagedName(const QString& name) {
    static const QStringList skip = {
        "node_modules", "package.json", "package-lock.json", "bun.lock",
        "bun.lockb", ".gitignore", "profile.json", ".live", ".DS_Store",
    };
    return !skip.contains(name);
}

void copyRecursive(const fs::path& from, const fs::path& to, std::error_code& ec) {
    if (fs::is_directory(from)) {
        fs::create_directories(to, ec);
        for (const auto& entry : fs::directory_iterator(from, ec)) {
            if (ec)
                return;
            const auto name = QString::fromStdString(entry.path().filename().string());
            if (!isManagedName(name))
                continue;
            copyRecursive(entry.path(), to / entry.path().filename(), ec);
            if (ec)
                return;
        }
        return;
    }
    fs::create_directories(to.parent_path(), ec);
    if (ec)
        return;
    fs::copy_file(from, to, fs::copy_options::overwrite_existing, ec);
}

bool removeAll(const fs::path& path, QString* error) {
    std::error_code ec;
    fs::remove_all(path, ec);
    if (ec) {
        if (error)
            *error = QString::fromStdString(ec.message());
        return false;
    }
    return true;
}

} // namespace

ProfileManager::ProfileManager(QObject* parent)
    : QObject(parent) {
    ensureLayout();
    loadState();
    reload();
}

void ProfileManager::ensureLayout() {
    std::error_code ec;
    fs::create_directories(Paths::profilesRoot(), ec);
    fs::create_directories(Paths::trashRoot(), ec);
    fs::create_directories(Paths::opencodeLive(), ec);
}

bool ProfileManager::loadState() {
    auto map = ConfigParser::parseJsonFile(Paths::stateFile());
    if (!map)
        return false;
    m_activeId = map->value(QStringLiteral("activeProfileId")).toString();
    return true;
}

bool ProfileManager::saveState() const {
    QVariantMap map;
    map.insert(QStringLiteral("activeProfileId"), m_activeId);
    map.insert(QStringLiteral("version"), 1);
    return ConfigParser::writeJsonFile(Paths::stateFile(), map);
}

bool ProfileManager::loadMeta(const fs::path& dir, Meta* out) const {
    auto map = ConfigParser::parseJsonFile(dir / kMetaFile);
    if (!map)
        return false;
    out->id = map->value(QStringLiteral("id")).toString();
    out->name = map->value(QStringLiteral("name")).toString();
    out->description = map->value(QStringLiteral("description")).toString();
    out->color = map->value(QStringLiteral("color")).toString();
    out->icon = map->value(QStringLiteral("icon")).toString();
    out->createdAt = map->value(QStringLiteral("createdAt")).toLongLong();
    out->updatedAt = map->value(QStringLiteral("updatedAt")).toLongLong();
    if (out->id.isEmpty())
        out->id = QString::fromStdString(dir.filename().string());
    if (out->name.isEmpty())
        out->name = out->id;
    if (out->color.isEmpty())
        out->color = QStringLiteral("#6C8CFF");
    return true;
}

bool ProfileManager::saveMeta(const fs::path& dir, const Meta& meta) const {
    QVariantMap map;
    map.insert(QStringLiteral("id"), meta.id);
    map.insert(QStringLiteral("name"), meta.name);
    map.insert(QStringLiteral("description"), meta.description);
    map.insert(QStringLiteral("color"), meta.color);
    map.insert(QStringLiteral("icon"), meta.icon);
    map.insert(QStringLiteral("createdAt"), meta.createdAt);
    map.insert(QStringLiteral("updatedAt"), meta.updatedAt);
    return ConfigParser::writeJsonFile(dir / kMetaFile, map);
}

fs::path ProfileManager::profileDir(const QString& id) const {
    return Paths::profilesRoot() / id.toStdString();
}

QString ProfileManager::uniqueId(const QString& name) const {
    QString base = name.toLower();
    base.replace(QRegularExpression(QStringLiteral("[^a-z0-9]+")), QStringLiteral("-"));
    base = base.trimmed();
    while (base.startsWith('-'))
        base.remove(0, 1);
    while (base.endsWith('-'))
        base.chop(1);
    if (base.isEmpty())
        base = QStringLiteral("profile");
    QString id = base;
    int i = 2;
    while (fs::exists(profileDir(id))) {
        id = QStringLiteral("%1-%2").arg(base).arg(i++);
    }
    return id;
}

Profile ProfileManager::buildProfile(const Meta& meta, bool isActive) const {
    Profile p;
    p.id = meta.id;
    p.name = meta.name;
    p.description = meta.description;
    p.color = meta.color;
    p.icon = meta.icon;
    p.createdAt = meta.createdAt;
    p.updatedAt = meta.updatedAt;
    p.isActive = isActive;
    p.directory = profileDir(meta.id);
    p.summary = ConfigParser::summarizeDirectory(p.directory);
    return p;
}

void ProfileManager::reload() {
    m_profiles.clear();
    std::error_code ec;
    if (!fs::exists(Paths::profilesRoot())) {
        emit changed();
        return;
    }
    for (const auto& entry : fs::directory_iterator(Paths::profilesRoot(), ec)) {
        if (!entry.is_directory())
            continue;
        Meta meta;
        if (!loadMeta(entry.path(), &meta)) {
            meta.id = QString::fromStdString(entry.path().filename().string());
            meta.name = meta.id;
            meta.color = QStringLiteral("#6C8CFF");
            meta.createdAt = QDateTime::currentSecsSinceEpoch();
            meta.updatedAt = meta.createdAt;
            saveMeta(entry.path(), meta);
        }
        m_profiles.push_back(buildProfile(meta, meta.id == m_activeId));
    }
    std::sort(m_profiles.begin(), m_profiles.end(), [](const Profile& a, const Profile& b) {
        if (a.isActive != b.isActive)
            return a.isActive;
        return a.name.compare(b.name, Qt::CaseInsensitive) < 0;
    });
    emit changed();
}

std::optional<Profile> ProfileManager::find(const QString& id) const {
    for (const auto& p : m_profiles) {
        if (p.id == id)
            return p;
    }
    return std::nullopt;
}

QVariantList ProfileManager::toVariantList() const {
    QVariantList list;
    list.reserve(static_cast<int>(m_profiles.size()));
    for (const auto& p : m_profiles) {
        QVariantMap m;
        m.insert(QStringLiteral("id"), p.id);
        m.insert(QStringLiteral("name"), p.name);
        m.insert(QStringLiteral("description"), p.description);
        m.insert(QStringLiteral("color"), p.color);
        m.insert(QStringLiteral("icon"), p.icon);
        m.insert(QStringLiteral("createdAt"), p.createdAt);
        m.insert(QStringLiteral("updatedAt"), p.updatedAt);
        m.insert(QStringLiteral("isActive"), p.isActive);
        m.insert(QStringLiteral("model"), p.summary.model);
        m.insert(QStringLiteral("smallModel"), p.summary.smallModel);
        m.insert(QStringLiteral("defaultAgent"), p.summary.defaultAgent);
        m.insert(QStringLiteral("providers"), p.summary.providers);
        m.insert(QStringLiteral("mcpServers"), p.summary.mcpServers);
        m.insert(QStringLiteral("plugins"), p.summary.plugins);
        m.insert(QStringLiteral("agentCount"), p.summary.agentCount);
        m.insert(QStringLiteral("commandCount"), p.summary.commandCount);
        m.insert(QStringLiteral("skillCount"), p.summary.skillCount);
        m.insert(QStringLiteral("hasTui"), p.summary.hasTui);
        m.insert(QStringLiteral("providerCount"), p.summary.providers.size());
        m.insert(QStringLiteral("mcpCount"), p.summary.mcpServers.size());
        m.insert(QStringLiteral("pluginCount"), p.summary.plugins.size());
        m.insert(QStringLiteral("rawPreview"), p.summary.rawPreview);
        m.insert(QStringLiteral("path"), QString::fromStdString(p.directory.string()));
        list.push_back(m);
    }
    return list;
}

bool ProfileManager::copyConfigTree(const fs::path& from, const fs::path& to, QString* error) const {
    if (!fs::exists(from)) {
        fs::create_directories(to);
        return true;
    }
    std::error_code ec;
    copyRecursive(from, to, ec);
    if (ec) {
        if (error)
            *error = QString::fromStdString(ec.message());
        return false;
    }
    return true;
}

bool ProfileManager::snapshotLiveInto(const fs::path& profileDir, QString* error) const {
    return copyConfigTree(Paths::opencodeLive(), profileDir, error);
}

bool ProfileManager::replaceLiveWith(const fs::path& profileDir, QString* error) const {
    const auto live = Paths::opencodeLive();
    const auto stamp = QString::number(QDateTime::currentMSecsSinceEpoch());
    const auto backup = Paths::trashRoot() / ("live-backup-" + stamp.toStdString());

    std::error_code ec;
    if (fs::exists(live)) {
        fs::create_directories(Paths::trashRoot(), ec);
        fs::rename(live, backup, ec);
        if (ec) {
            // fallback copy+remove
            if (!copyConfigTree(live, backup, error))
                return false;
            if (!removeAll(live, error))
                return false;
        }
    }

    fs::create_directories(live, ec);
    if (!copyConfigTree(profileDir, live, error)) {
        // attempt restore
        if (fs::exists(backup)) {
            removeAll(live, nullptr);
            std::error_code ec2;
            fs::rename(backup, live, ec2);
        }
        return false;
    }

    // restore package scaffolding if present in backup (plugins deps)
    for (const char* name : {"package.json", "package-lock.json", "bun.lock", "bun.lockb", "node_modules"}) {
        const auto src = backup / name;
        const auto dst = live / name;
        if (fs::exists(src) && !fs::exists(dst)) {
            std::error_code c;
            if (fs::is_directory(src))
                fs::copy(src, dst, fs::copy_options::recursive | fs::copy_options::skip_existing, c);
            else
                fs::copy_file(src, dst, fs::copy_options::skip_existing, c);
        }
    }

    // mark active profile
    QFile link(QString::fromStdString((live / kLiveLink).string()));
    if (link.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        link.write(QString::fromStdString(profileDir.filename().string()).toUtf8());
    }
    return true;
}

bool ProfileManager::create(const QString& name, const QString& description, const QString& color,
                            bool cloneLive, QString* error) {
    if (name.trimmed().isEmpty()) {
        if (error)
            *error = QStringLiteral("名称不能为空");
        return false;
    }
    ensureLayout();
    const QString id = uniqueId(name);
    const auto dir = profileDir(id);
    std::error_code ec;
    fs::create_directories(dir, ec);
    if (ec) {
        if (error)
            *error = QString::fromStdString(ec.message());
        return false;
    }

    if (cloneLive) {
        if (!snapshotLiveInto(dir, error))
            return false;
    } else {
        QVariantMap cfg;
        cfg.insert(QStringLiteral("$schema"), QStringLiteral("https://opencode.ai/config.json"));
        ConfigParser::writeJsonFile(dir / "opencode.json", cfg);
    }

    Meta meta;
    meta.id = id;
    meta.name = name.trimmed();
    meta.description = description.trimmed();
    meta.color = color.isEmpty() ? QStringLiteral("#6C8CFF") : color;
    meta.createdAt = QDateTime::currentSecsSinceEpoch();
    meta.updatedAt = meta.createdAt;
    if (!saveMeta(dir, meta)) {
        if (error)
            *error = QStringLiteral("无法写入 profile 元数据");
        return false;
    }
    reload();
    return true;
}

bool ProfileManager::rename(const QString& id, const QString& name, QString* error) {
    Meta meta;
    if (!loadMeta(profileDir(id), &meta)) {
        if (error)
            *error = QStringLiteral("配置不存在");
        return false;
    }
    meta.name = name.trimmed();
    meta.updatedAt = QDateTime::currentSecsSinceEpoch();
    if (!saveMeta(profileDir(id), meta)) {
        if (error)
            *error = QStringLiteral("保存失败");
        return false;
    }
    reload();
    return true;
}

bool ProfileManager::setDescription(const QString& id, const QString& description, QString* error) {
    Meta meta;
    if (!loadMeta(profileDir(id), &meta)) {
        if (error)
            *error = QStringLiteral("配置不存在");
        return false;
    }
    meta.description = description.trimmed();
    meta.updatedAt = QDateTime::currentSecsSinceEpoch();
    if (!saveMeta(profileDir(id), meta)) {
        if (error)
            *error = QStringLiteral("保存失败");
        return false;
    }
    reload();
    return true;
}

bool ProfileManager::setColor(const QString& id, const QString& color, QString* error) {
    Meta meta;
    if (!loadMeta(profileDir(id), &meta)) {
        if (error)
            *error = QStringLiteral("配置不存在");
        return false;
    }
    meta.color = color;
    meta.updatedAt = QDateTime::currentSecsSinceEpoch();
    if (!saveMeta(profileDir(id), meta)) {
        if (error)
            *error = QStringLiteral("保存失败");
        return false;
    }
    reload();
    return true;
}

bool ProfileManager::remove(const QString& id, QString* error) {
    if (id == m_activeId) {
        if (error)
            *error = QStringLiteral("无法删除当前激活的配置，请先切换到其他配置");
        return false;
    }
    const auto dir = profileDir(id);
    if (!fs::exists(dir)) {
        if (error)
            *error = QStringLiteral("配置不存在");
        return false;
    }
    const auto trash = Paths::trashRoot() / (id.toStdString() + "-" + std::to_string(QDateTime::currentMSecsSinceEpoch()));
    std::error_code ec;
    fs::create_directories(Paths::trashRoot(), ec);
    fs::rename(dir, trash, ec);
    if (ec) {
        if (!copyConfigTree(dir, trash, error))
            return false;
        if (!removeAll(dir, error))
            return false;
    }
    reload();
    return true;
}

bool ProfileManager::duplicate(const QString& id, const QString& newName, QString* error) {
    const auto src = profileDir(id);
    if (!fs::exists(src)) {
        if (error)
            *error = QStringLiteral("配置不存在");
        return false;
    }
    const QString name = newName.trimmed().isEmpty() ? (id + QStringLiteral(" 副本")) : newName.trimmed();
    const QString newId = uniqueId(name);
    const auto dst = profileDir(newId);
    if (!copyConfigTree(src, dst, error))
        return false;
    Meta meta;
    loadMeta(src, &meta);
    meta.id = newId;
    meta.name = name;
    meta.createdAt = QDateTime::currentSecsSinceEpoch();
    meta.updatedAt = meta.createdAt;
    saveMeta(dst, meta);
    reload();
    return true;
}

bool ProfileManager::activate(const QString& id, QString* error) {
    const auto dir = profileDir(id);
    if (!fs::exists(dir)) {
        if (error)
            *error = QStringLiteral("配置不存在");
        return false;
    }

    // Before overwriting live, if current live is not tracked, auto-save it
    if (m_activeId.isEmpty() && fs::exists(Paths::opencodeLive() / "opencode.json")) {
        // optional safety: snapshot unnamed live as "autosave"
    } else if (!m_activeId.isEmpty() && m_activeId != id) {
        // save current live edits back into the previously active profile
        const auto prev = profileDir(m_activeId);
        if (fs::exists(prev)) {
            // clear managed files first then resnapshot to pick up live edits
            for (const auto& name : ConfigParser::configFileNames()) {
                std::error_code ec;
                fs::remove(prev / name.toStdString(), ec);
            }
            for (const auto& name : ConfigParser::managedDirNames()) {
                std::error_code ec;
                fs::remove_all(prev / name.toStdString(), ec);
            }
            snapshotLiveInto(prev, nullptr);
            Meta meta;
            if (loadMeta(prev, &meta)) {
                meta.updatedAt = QDateTime::currentSecsSinceEpoch();
                saveMeta(prev, meta);
            }
        }
    }

    if (!replaceLiveWith(dir, error))
        return false;

    m_activeId = id;
    saveState();
    reload();
    return true;
}

bool ProfileManager::captureLiveAs(const QString& name, QString* error) {
    return create(name, QStringLiteral("从当前 live 配置捕获"), QStringLiteral("#34D399"), true, error);
}

bool ProfileManager::openInFinder(const QString& id, QString* error) {
    const auto dir = id.isEmpty() ? Paths::opencodeLive() : profileDir(id);
    if (!fs::exists(dir)) {
        if (error)
            *error = QStringLiteral("路径不存在");
        return false;
    }
    return QDesktopServices::openUrl(QUrl::fromLocalFile(QString::fromStdString(dir.string())));
}

bool ProfileManager::importFromPath(const QString& path, const QString& name, QString* error) {
    fs::path src{Paths::expandUser(path.toStdString())};
    if (!fs::exists(src)) {
        if (error)
            *error = QStringLiteral("路径不存在");
        return false;
    }
    if (fs::is_regular_file(src))
        src = src.parent_path();
    const QString n = name.trimmed().isEmpty() ? QString::fromStdString(src.filename().string()) : name.trimmed();
    const QString id = uniqueId(n);
    const auto dst = profileDir(id);
    if (!copyConfigTree(src, dst, error))
        return false;
    Meta meta;
    meta.id = id;
    meta.name = n;
    meta.description = QStringLiteral("导入自 %1").arg(QString::fromStdString(src.string()));
    meta.color = QStringLiteral("#F59E0B");
    meta.createdAt = QDateTime::currentSecsSinceEpoch();
    meta.updatedAt = meta.createdAt;
    saveMeta(dst, meta);
    reload();
    return true;
}

bool ProfileManager::exportToPath(const QString& id, const QString& destDir, QString* error) {
    const auto src = profileDir(id);
    if (!fs::exists(src)) {
        if (error)
            *error = QStringLiteral("配置不存在");
        return false;
    }
    fs::path dst{Paths::expandUser(destDir.toStdString())};
    dst /= id.toStdString();
    if (!copyConfigTree(src, dst, error))
        return false;
    return true;
}

QVariantMap ProfileManager::readConfig(const QString& id, QString* error) const {
    const auto dir = profileDir(id);
    if (!fs::exists(dir)) {
        if (error)
            *error = QStringLiteral("配置不存在");
        return {};
    }
    return ConfigParser::loadConfigMap(dir);
}

bool ProfileManager::writeConfig(const QString& id, const QVariantMap& cfg, QString* error) {
    const auto dir = profileDir(id);
    if (!fs::exists(dir)) {
        if (error)
            *error = QStringLiteral("配置不存在");
        return false;
    }
    auto path = ConfigParser::findConfigFile(dir);
    // Prefer .json when writing structured edits; migrate away from missing file
    if (!fs::exists(path) || path.extension() == ".jsonc")
        path = dir / "opencode.json";
    if (!ConfigParser::writeJsonFile(path, cfg)) {
        if (error)
            *error = QStringLiteral("写入配置失败");
        return false;
    }
    Meta meta;
    if (loadMeta(dir, &meta)) {
        meta.updatedAt = QDateTime::currentSecsSinceEpoch();
        saveMeta(dir, meta);
    }
    if (id == m_activeId)
        syncActiveToLive(nullptr);
    reload();
    return true;
}

bool ProfileManager::writeConfigText(const QString& id, const QString& jsonText, QString* error) {
    auto parsed = ConfigParser::parseJsonText(jsonText, error);
    if (!parsed)
        return false;
    return writeConfig(id, *parsed, error);
}

QString ProfileManager::configText(const QString& id, QString* error) const {
    const auto dir = profileDir(id);
    if (!fs::exists(dir)) {
        if (error)
            *error = QStringLiteral("配置不存在");
        return {};
    }
    const auto path = ConfigParser::findConfigFile(dir);
    QFile f(QString::fromStdString(path.string()));
    if (!f.open(QIODevice::ReadOnly)) {
        if (error)
            *error = QStringLiteral("无法读取配置文件");
        return {};
    }
    return ConfigParser::prettyJson(f.readAll());
}

bool ProfileManager::updateGeneral(const QString& id, const QVariantMap& general, QString* error) {
    auto cfg = readConfig(id, error);
    if (cfg.isEmpty() && error && !error->isEmpty())
        return false;
    cfg = ConfigParser::applyGeneral(cfg, general);
    return writeConfig(id, cfg, error);
}

bool ProfileManager::upsertProvider(const QString& id, const QString& providerId,
                                    const QVariantMap& provider, QString* error) {
    if (providerId.trimmed().isEmpty()) {
        if (error)
            *error = QStringLiteral("Provider ID 不能为空");
        return false;
    }
    auto cfg = readConfig(id, error);
    cfg = ConfigParser::upsertProvider(cfg, providerId.trimmed(), provider);
    return writeConfig(id, cfg, error);
}

bool ProfileManager::removeProvider(const QString& id, const QString& providerId, QString* error) {
    auto cfg = readConfig(id, error);
    cfg = ConfigParser::removeProvider(cfg, providerId);
    return writeConfig(id, cfg, error);
}

bool ProfileManager::renameProvider(const QString& id, const QString& oldProviderId,
                                    const QString& newProviderId, QString* error) {
    if (newProviderId.trimmed().isEmpty()) {
        if (error)
            *error = QStringLiteral("新 Provider ID 不能为空");
        return false;
    }
    auto cfg = readConfig(id, error);
    cfg = ConfigParser::renameProvider(cfg, oldProviderId, newProviderId.trimmed());
    return writeConfig(id, cfg, error);
}

bool ProfileManager::upsertMcp(const QString& id, const QString& serverId, const QVariantMap& server,
                               QString* error) {
    if (serverId.trimmed().isEmpty()) {
        if (error)
            *error = QStringLiteral("MCP 名称不能为空");
        return false;
    }
    auto cfg = readConfig(id, error);
    cfg = ConfigParser::upsertMcp(cfg, serverId.trimmed(), server);
    return writeConfig(id, cfg, error);
}

bool ProfileManager::removeMcp(const QString& id, const QString& serverId, QString* error) {
    auto cfg = readConfig(id, error);
    cfg = ConfigParser::removeMcp(cfg, serverId);
    return writeConfig(id, cfg, error);
}

bool ProfileManager::syncActiveToLive(QString* error) {
    if (m_activeId.isEmpty())
        return true;
    const auto dir = profileDir(m_activeId);
    if (!fs::exists(dir))
        return true;
    // Only sync opencode config file into live, keep rest of live structure
    const auto src = ConfigParser::findConfigFile(dir);
    if (!fs::exists(src))
        return true;
    const auto live = Paths::opencodeLive();
    fs::create_directories(live);
    auto dst = live / "opencode.json";
    // If live uses jsonc, prefer writing jsonc only if it already exists exclusively
    if (fs::exists(live / "opencode.jsonc") && !fs::exists(live / "opencode.json"))
        dst = live / "opencode.jsonc";
    std::error_code ec;
    fs::copy_file(src, dst, fs::copy_options::overwrite_existing, ec);
    if (ec) {
        if (error)
            *error = QString::fromStdString(ec.message());
        return false;
    }
    return true;
}

} // namespace ocs
