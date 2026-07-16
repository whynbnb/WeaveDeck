#include "core/AppController.hpp"
#include "core/Paths.hpp"
#include "core/ConfigParser.hpp"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

namespace ocs {

AppController::AppController(QObject* parent)
    : QObject(parent) {
    connect(&m_manager, &ProfileManager::changed, this, [this] {
        if (m_selectedId.isEmpty() && !m_manager.profiles().empty())
            m_selectedId = m_manager.profiles().front().id;
        else if (!m_selectedId.isEmpty() && !m_manager.find(m_selectedId)) {
            m_selectedId = m_manager.profiles().empty() ? QString{} : m_manager.profiles().front().id;
        }
        loadEditorDocument();
        emit profilesChanged();
        emit selectedIdChanged();
    });
    if (!m_manager.profiles().empty()) {
        m_selectedId = m_manager.profiles().front().id;
        loadEditorDocument();
    }
}

void AppController::loadEditorDocument() {
    m_cfg.clear();
    m_general.clear();
    m_providers.clear();
    m_mcp.clear();
    m_plugins.clear();
    m_raw.clear();
    if (m_selectedId.isEmpty()) {
        emit configChanged();
        emit selectedProviderIdChanged();
        emit selectedMcpIdChanged();
        return;
    }
    m_cfg = m_manager.readConfig(m_selectedId);
    m_general = ConfigParser::generalView(m_cfg);
    m_providers = ConfigParser::providersView(m_cfg);
    m_mcp = ConfigParser::mcpView(m_cfg);
    m_plugins = ConfigParser::pluginsView(m_cfg);
    m_raw = ConfigParser::prettyMap(m_cfg);

    bool providerOk = false;
    for (const auto& item : m_providers) {
        if (item.toMap().value(QStringLiteral("id")).toString() == m_providerId) {
            providerOk = true;
            break;
        }
    }
    if (!providerOk)
        m_providerId = m_providers.isEmpty() ? QString{}
                                             : m_providers.first().toMap().value(QStringLiteral("id")).toString();

    bool mcpOk = false;
    for (const auto& item : m_mcp) {
        if (item.toMap().value(QStringLiteral("id")).toString() == m_mcpId) {
            mcpOk = true;
            break;
        }
    }
    if (!mcpOk)
        m_mcpId = m_mcp.isEmpty() ? QString{}
                                  : m_mcp.first().toMap().value(QStringLiteral("id")).toString();

    emit configChanged();
    emit selectedProviderIdChanged();
    emit selectedMcpIdChanged();
}

QVariantList AppController::profiles() const {
    if (m_search.trimmed().isEmpty())
        return m_manager.toVariantList();
    const QString q = m_search.trimmed().toLower();
    QVariantList filtered;
    for (const auto& item : m_manager.toVariantList()) {
        const auto m = item.toMap();
        const QString hay = (m.value(QStringLiteral("name")).toString() + QLatin1Char(' ')
                             + m.value(QStringLiteral("description")).toString() + QLatin1Char(' ')
                             + m.value(QStringLiteral("model")).toString() + QLatin1Char(' ')
                             + m.value(QStringLiteral("providers")).toStringList().join(QLatin1Char(' ')))
                                .toLower();
        if (hay.contains(q))
            filtered.push_back(item);
    }
    return filtered;
}

QString AppController::activeId() const { return m_manager.activeId(); }
QString AppController::livePath() const { return QString::fromStdString(Paths::opencodeLive().string()); }
QString AppController::profilesPath() const { return QString::fromStdString(Paths::profilesRoot().string()); }

QVariantMap AppController::selectedProfile() const {
    if (auto p = m_manager.find(m_selectedId)) {
        for (const auto& item : m_manager.toVariantList()) {
            const auto m = item.toMap();
            if (m.value(QStringLiteral("id")).toString() == m_selectedId)
                return m;
        }
    }
    return {};
}

QVariantList AppController::generalFields() const { return ConfigParser::generalFieldMeta(); }
QVariantList AppController::providerFields() const { return ConfigParser::providerFieldMeta(); }
QVariantList AppController::mcpFields() const { return ConfigParser::mcpFieldMeta(); }

QVariantMap AppController::selectedProvider() const {
    for (const auto& item : m_providers) {
        const auto m = item.toMap();
        if (m.value(QStringLiteral("id")).toString() == m_providerId)
            return m;
    }
    return {};
}

QVariantMap AppController::selectedMcp() const {
    for (const auto& item : m_mcp) {
        const auto m = item.toMap();
        if (m.value(QStringLiteral("id")).toString() == m_mcpId)
            return m;
    }
    return {};
}

void AppController::setSelectedId(const QString& id) {
    if (m_selectedId == id)
        return;
    m_selectedId = id;
    loadEditorDocument();
    emit selectedIdChanged();
}

void AppController::setSearchText(const QString& text) {
    if (m_search == text)
        return;
    m_search = text;
    emit searchTextChanged();
    emit profilesChanged();
}

void AppController::setEditorSection(const QString& section) {
    if (m_section == section)
        return;
    m_section = section;
    emit editorSectionChanged();
}

void AppController::setSelectedProviderId(const QString& id) {
    if (m_providerId == id)
        return;
    m_providerId = id;
    emit selectedProviderIdChanged();
}

void AppController::setSelectedMcpId(const QString& id) {
    if (m_mcpId == id)
        return;
    m_mcpId = id;
    emit selectedMcpIdChanged();
}

void AppController::setEditMode(const QString& mode) {
    if (m_editMode == mode)
        return;
    m_editMode = mode;
    emit editModeChanged();
}

void AppController::setStatus(const QString& msg) {
    m_status = msg;
    emit statusMessageChanged();
}

void AppController::setBusy(bool b) {
    if (m_busy == b)
        return;
    m_busy = b;
    emit busyChanged();
}

void AppController::toastOk(const QString& msg) {
    setStatus(msg);
    emit toast(msg, QStringLiteral("ok"));
}

void AppController::toastErr(const QString& msg) {
    setStatus(msg);
    emit toast(msg, QStringLiteral("error"));
}

void AppController::refresh() {
    m_manager.reload();
    toastOk(QStringLiteral("已刷新"));
}

bool AppController::createProfile(const QString& name, const QString& description,
                                  const QString& color, bool cloneLive) {
    setBusy(true);
    QString err;
    const bool ok = m_manager.create(name, description, color, cloneLive, &err);
    setBusy(false);
    if (!ok) {
        toastErr(err);
        return false;
    }
    toastOk(QStringLiteral("已创建配置「%1」").arg(name));
    return true;
}

bool AppController::activateProfile(const QString& id) {
    setBusy(true);
    QString err;
    const bool ok = m_manager.activate(id, &err);
    setBusy(false);
    if (!ok) {
        toastErr(err);
        return false;
    }
    auto p = m_manager.find(id);
    toastOk(QStringLiteral("已切换到「%1」— 请重启 opencode 生效").arg(p ? p->name : id));
    return true;
}

bool AppController::deleteProfile(const QString& id) {
    QString err;
    if (!m_manager.remove(id, &err)) {
        toastErr(err);
        return false;
    }
    toastOk(QStringLiteral("已删除配置"));
    return true;
}

bool AppController::duplicateProfile(const QString& id, const QString& newName) {
    QString err;
    if (!m_manager.duplicate(id, newName, &err)) {
        toastErr(err);
        return false;
    }
    toastOk(QStringLiteral("已复制配置"));
    return true;
}

bool AppController::renameProfile(const QString& id, const QString& name) {
    QString err;
    if (!m_manager.rename(id, name, &err)) {
        toastErr(err);
        return false;
    }
    toastOk(QStringLiteral("已重命名"));
    return true;
}

bool AppController::updateDescription(const QString& id, const QString& description) {
    QString err;
    if (!m_manager.setDescription(id, description, &err)) {
        toastErr(err);
        return false;
    }
    return true;
}

bool AppController::updateColor(const QString& id, const QString& color) {
    QString err;
    if (!m_manager.setColor(id, color, &err)) {
        toastErr(err);
        return false;
    }
    return true;
}

bool AppController::captureLive(const QString& name) {
    QString err;
    if (!m_manager.captureLiveAs(name, &err)) {
        toastErr(err);
        return false;
    }
    toastOk(QStringLiteral("已捕获当前 live 配置"));
    return true;
}

bool AppController::openProfileFolder(const QString& id) {
    QString err;
    if (!m_manager.openInFinder(id, &err)) {
        toastErr(err);
        return false;
    }
    return true;
}

bool AppController::openLiveFolder() {
    QString err;
    if (!m_manager.openInFinder(QString{}, &err)) {
        toastErr(err);
        return false;
    }
    return true;
}

bool AppController::importFolder(const QString& path, const QString& name) {
    QString err;
    if (!m_manager.importFromPath(path, name, &err)) {
        toastErr(err);
        return false;
    }
    toastOk(QStringLiteral("导入成功"));
    return true;
}

bool AppController::exportProfile(const QString& id, const QString& destDir) {
    QString err;
    if (!m_manager.exportToPath(id, destDir, &err)) {
        toastErr(err);
        return false;
    }
    toastOk(QStringLiteral("导出成功"));
    return true;
}

QString AppController::shellHint(const QString& id) const {
    auto p = m_manager.find(id);
    if (!p)
        return {};
    const QString dir = QString::fromStdString(p->directory.string());
    return QStringLiteral("# 不修改全局配置，仅本次会话使用该 profile:\n"
                          "export OPENCODE_CONFIG_DIR=\"%1\"\n"
                          "opencode\n\n"
                          "# 或只叠加 opencode.json:\n"
                          "export OPENCODE_CONFIG=\"%1/opencode.json\"\n"
                          "opencode")
        .arg(dir);
}

QVariantMap AppController::liveSummary() const {
    const auto s = ConfigParser::summarizeDirectory(Paths::opencodeLive());
    QVariantMap m;
    m.insert(QStringLiteral("model"), s.model);
    m.insert(QStringLiteral("providers"), s.providers);
    m.insert(QStringLiteral("providerCount"), s.providers.size());
    m.insert(QStringLiteral("mcpCount"), s.mcpServers.size());
    m.insert(QStringLiteral("agentCount"), s.agentCount);
    m.insert(QStringLiteral("path"), livePath());
    m.insert(QStringLiteral("rawPreview"), s.rawPreview);
    return m;
}

void AppController::reloadConfig() {
    loadEditorDocument();
    toastOk(QStringLiteral("配置已重新加载"));
}

bool AppController::saveGeneral(const QVariantMap& general) {
    QString err;
    if (!m_manager.updateGeneral(m_selectedId, general, &err)) {
        toastErr(err.isEmpty() ? QStringLiteral("保存失败") : err);
        return false;
    }
    toastOk(QStringLiteral("常规设置已保存"));
    return true;
}

bool AppController::saveRawConfig(const QString& jsonText) {
    QString err;
    if (!m_manager.writeConfigText(m_selectedId, jsonText, &err)) {
        toastErr(err.isEmpty() ? QStringLiteral("JSON 无效") : err);
        return false;
    }
    toastOk(QStringLiteral("完整配置已保存"));
    return true;
}

QVariantMap AppController::buildProviderObject(const QVariantMap& form, const QString& modelsText,
                                               const QVariantMap& existing) const {
    QVariantMap obj = existing;
    const QString npm = form.value(QStringLiteral("npm")).toString().trimmed();
    if (npm.isEmpty())
        obj.remove(QStringLiteral("npm"));
    else
        obj.insert(QStringLiteral("npm"), npm);

    const QString name = form.value(QStringLiteral("name")).toString().trimmed();
    if (name.isEmpty())
        obj.remove(QStringLiteral("name"));
    else
        obj.insert(QStringLiteral("name"), name);

    const QString api = form.value(QStringLiteral("api")).toString().trimmed();
    if (api.isEmpty())
        obj.remove(QStringLiteral("api"));
    else
        obj.insert(QStringLiteral("api"), api);

    auto options = obj.value(QStringLiteral("options")).toMap();
    const QString apiKey = form.value(QStringLiteral("apiKey")).toString();
    if (!apiKey.isEmpty())
        options.insert(QStringLiteral("apiKey"), apiKey);
    // keep existing key if form left blank intentionally? GUI always sends current value.

    const QString baseURL = form.value(QStringLiteral("baseURL")).toString().trimmed();
    if (baseURL.isEmpty())
        options.remove(QStringLiteral("baseURL"));
    else
        options.insert(QStringLiteral("baseURL"), baseURL);

    if (form.value(QStringLiteral("setCacheKey")).toBool())
        options.insert(QStringLiteral("setCacheKey"), true);
    else
        options.remove(QStringLiteral("setCacheKey"));

    const QString timeout = form.value(QStringLiteral("timeout")).toString().trimmed();
    if (timeout.isEmpty())
        options.remove(QStringLiteral("timeout"));
    else if (timeout == QStringLiteral("false"))
        options.insert(QStringLiteral("timeout"), false);
    else
        options.insert(QStringLiteral("timeout"), timeout.toLongLong());

    const QString enterpriseUrl = form.value(QStringLiteral("enterpriseUrl")).toString().trimmed();
    if (enterpriseUrl.isEmpty())
        options.remove(QStringLiteral("enterpriseUrl"));
    else
        options.insert(QStringLiteral("enterpriseUrl"), enterpriseUrl);

    if (options.isEmpty())
        obj.remove(QStringLiteral("options"));
    else
        obj.insert(QStringLiteral("options"), options);

    // models: one id per line; preserve existing model objects when id matches
    auto models = obj.value(QStringLiteral("models")).toMap();
    QVariantMap nextModels;
    const auto lines = modelsText.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
    for (const auto& line : lines) {
        const QString mid = line.trimmed();
        if (mid.isEmpty())
            continue;
        if (models.contains(mid))
            nextModels.insert(mid, models.value(mid));
        else {
            QVariantMap stub;
            stub.insert(QStringLiteral("name"), QString{});
            nextModels.insert(mid, stub);
        }
    }
    if (nextModels.isEmpty())
        obj.remove(QStringLiteral("models"));
    else
        obj.insert(QStringLiteral("models"), nextModels);

    return obj;
}

QVariantMap AppController::buildMcpObject(const QVariantMap& form, const QVariantMap& existing) const {
    QVariantMap obj = existing;
    const QString type = form.value(QStringLiteral("type")).toString().trimmed();
    if (!type.isEmpty())
        obj.insert(QStringLiteral("type"), type);

    if (form.contains(QStringLiteral("enabled")))
        obj.insert(QStringLiteral("enabled"), form.value(QStringLiteral("enabled")).toBool());

    if (type == QStringLiteral("remote") || form.value(QStringLiteral("url")).toString().trimmed().size()) {
        const QString url = form.value(QStringLiteral("url")).toString().trimmed();
        if (url.isEmpty())
            obj.remove(QStringLiteral("url"));
        else
            obj.insert(QStringLiteral("url"), url);
    }

    if (type == QStringLiteral("local") || form.value(QStringLiteral("command")).toString().trimmed().size()) {
        const QString cmd = form.value(QStringLiteral("command")).toString().trimmed();
        if (cmd.isEmpty())
            obj.remove(QStringLiteral("command"));
        else
            obj.insert(QStringLiteral("command"), cmd.split(QLatin1Char(' '), Qt::SkipEmptyParts));
    }

    const QString cwd = form.value(QStringLiteral("cwd")).toString().trimmed();
    if (cwd.isEmpty())
        obj.remove(QStringLiteral("cwd"));
    else
        obj.insert(QStringLiteral("cwd"), cwd);

    const QString timeout = form.value(QStringLiteral("timeout")).toString().trimmed();
    if (timeout.isEmpty())
        obj.remove(QStringLiteral("timeout"));
    else
        obj.insert(QStringLiteral("timeout"), timeout.toLongLong());

    return obj;
}

bool AppController::saveProviderGui(const QString& providerId, const QVariantMap& form,
                                    const QString& modelsText) {
    if (providerId.trimmed().isEmpty()) {
        toastErr(QStringLiteral("Provider ID 不能为空"));
        return false;
    }
    QVariantMap existing;
    for (const auto& item : m_providers) {
        const auto m = item.toMap();
        if (m.value(QStringLiteral("id")).toString() == providerId) {
            existing = m.value(QStringLiteral("object")).toMap();
            break;
        }
    }
    const auto obj = buildProviderObject(form, modelsText, existing);
    QString err;
    if (!m_manager.upsertProvider(m_selectedId, providerId.trimmed(), obj, &err)) {
        toastErr(err.isEmpty() ? QStringLiteral("保存 Provider 失败") : err);
        return false;
    }
    m_providerId = providerId.trimmed();
    toastOk(QStringLiteral("Provider「%1」已保存").arg(m_providerId));
    return true;
}

bool AppController::saveProviderJson(const QString& providerId, const QString& jsonText) {
    QString err;
    auto parsed = ConfigParser::parseJsonText(jsonText, &err);
    if (!parsed) {
        toastErr(err.isEmpty() ? QStringLiteral("Provider JSON 无效") : err);
        return false;
    }
    if (!m_manager.upsertProvider(m_selectedId, providerId.trimmed(), *parsed, &err)) {
        toastErr(err.isEmpty() ? QStringLiteral("保存失败") : err);
        return false;
    }
    m_providerId = providerId.trimmed();
    toastOk(QStringLiteral("Provider JSON 已保存"));
    return true;
}

bool AppController::addProvider(const QString& providerId) {
    QString id = providerId.trimmed();
    if (id.isEmpty())
        id = QStringLiteral("provider");
    // ensure unique
    QString candidate = id;
    int n = 2;
    while (true) {
        bool exists = false;
        for (const auto& item : m_providers) {
            if (item.toMap().value(QStringLiteral("id")).toString() == candidate) {
                exists = true;
                break;
            }
        }
        if (!exists)
            break;
        candidate = QStringLiteral("%1-%2").arg(id).arg(n++);
    }
    QVariantMap obj;
    obj.insert(QStringLiteral("npm"), QStringLiteral("@ai-sdk/openai-compatible"));
    QVariantMap options;
    options.insert(QStringLiteral("baseURL"), QStringLiteral("https://api.example.com/v1"));
    options.insert(QStringLiteral("apiKey"), QStringLiteral("{env:API_KEY}"));
    obj.insert(QStringLiteral("options"), options);
    QVariantMap models;
    QVariantMap modelStub;
    modelStub.insert(QStringLiteral("name"), QString{});
    models.insert(QStringLiteral("default-model"), modelStub);
    obj.insert(QStringLiteral("models"), models);

    QString err;
    if (!m_manager.upsertProvider(m_selectedId, candidate, obj, &err)) {
        toastErr(err.isEmpty() ? QStringLiteral("添加失败") : err);
        return false;
    }
    m_providerId = candidate;
    m_section = QStringLiteral("providers");
    emit editorSectionChanged();
    toastOk(QStringLiteral("已添加 Provider「%1」").arg(candidate));
    return true;
}

bool AppController::deleteProvider(const QString& providerId) {
    QString err;
    if (!m_manager.removeProvider(m_selectedId, providerId, &err)) {
        toastErr(err.isEmpty() ? QStringLiteral("删除失败") : err);
        return false;
    }
    toastOk(QStringLiteral("已删除 Provider"));
    return true;
}

bool AppController::renameProvider(const QString& oldId, const QString& newId) {
    QString err;
    if (!m_manager.renameProvider(m_selectedId, oldId, newId, &err)) {
        toastErr(err.isEmpty() ? QStringLiteral("重命名失败") : err);
        return false;
    }
    m_providerId = newId.trimmed();
    toastOk(QStringLiteral("Provider 已重命名"));
    return true;
}

bool AppController::saveMcpGui(const QString& serverId, const QVariantMap& form) {
    QVariantMap existing;
    for (const auto& item : m_mcp) {
        const auto m = item.toMap();
        if (m.value(QStringLiteral("id")).toString() == serverId) {
            existing = m.value(QStringLiteral("object")).toMap();
            break;
        }
    }
    const auto obj = buildMcpObject(form, existing);
    QString err;
    if (!m_manager.upsertMcp(m_selectedId, serverId, obj, &err)) {
        toastErr(err.isEmpty() ? QStringLiteral("保存 MCP 失败") : err);
        return false;
    }
    m_mcpId = serverId.trimmed();
    toastOk(QStringLiteral("MCP「%1」已保存").arg(m_mcpId));
    return true;
}

bool AppController::saveMcpJson(const QString& serverId, const QString& jsonText) {
    QString err;
    auto parsed = ConfigParser::parseJsonText(jsonText, &err);
    if (!parsed) {
        toastErr(err.isEmpty() ? QStringLiteral("MCP JSON 无效") : err);
        return false;
    }
    if (!m_manager.upsertMcp(m_selectedId, serverId, *parsed, &err)) {
        toastErr(err.isEmpty() ? QStringLiteral("保存失败") : err);
        return false;
    }
    m_mcpId = serverId.trimmed();
    toastOk(QStringLiteral("MCP JSON 已保存"));
    return true;
}

bool AppController::addMcp(const QString& serverId, const QString& type) {
    QString id = serverId.trimmed().isEmpty() ? QStringLiteral("mcp-server") : serverId.trimmed();
    QString candidate = id;
    int n = 2;
    while (true) {
        bool exists = false;
        for (const auto& item : m_mcp) {
            if (item.toMap().value(QStringLiteral("id")).toString() == candidate) {
                exists = true;
                break;
            }
        }
        if (!exists)
            break;
        candidate = QStringLiteral("%1-%2").arg(id).arg(n++);
    }
    QVariantMap obj;
    const QString t = type.isEmpty() ? QStringLiteral("local") : type;
    obj.insert(QStringLiteral("type"), t);
    obj.insert(QStringLiteral("enabled"), true);
    if (t == QStringLiteral("remote"))
        obj.insert(QStringLiteral("url"), QStringLiteral("https://example.com/mcp"));
    else
        obj.insert(QStringLiteral("command"), QStringList{QStringLiteral("npx"), QStringLiteral("-y"), QStringLiteral("@modelcontextprotocol/server-everything")});

    QString err;
    if (!m_manager.upsertMcp(m_selectedId, candidate, obj, &err)) {
        toastErr(err.isEmpty() ? QStringLiteral("添加失败") : err);
        return false;
    }
    m_mcpId = candidate;
    m_section = QStringLiteral("mcp");
    emit editorSectionChanged();
    toastOk(QStringLiteral("已添加 MCP「%1」").arg(candidate));
    return true;
}

bool AppController::deleteMcp(const QString& serverId) {
    QString err;
    if (!m_manager.removeMcp(m_selectedId, serverId, &err)) {
        toastErr(err.isEmpty() ? QStringLiteral("删除失败") : err);
        return false;
    }
    toastOk(QStringLiteral("已删除 MCP"));
    return true;
}

QString AppController::fieldHelp(const QString& section, const QString& key) const {
    QVariantList fields;
    if (section == QStringLiteral("general"))
        fields = ConfigParser::generalFieldMeta();
    else if (section == QStringLiteral("provider"))
        fields = ConfigParser::providerFieldMeta();
    else if (section == QStringLiteral("mcp"))
        fields = ConfigParser::mcpFieldMeta();
    for (const auto& item : fields) {
        const auto m = item.toMap();
        if (m.value(QStringLiteral("key")).toString() == key)
            return m.value(QStringLiteral("help")).toString();
    }
    return {};
}

} // namespace ocs
