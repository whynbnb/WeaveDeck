#include "core/ConfigParser.hpp"

#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QDirIterator>

namespace ocs {
namespace {

QString stripJsonc(QString text) {
    QString out;
    out.reserve(text.size());
    bool inString = false;
    bool escape = false;
    for (int i = 0; i < text.size(); ++i) {
        const QChar c = text[i];
        if (inString) {
            out += c;
            if (escape) {
                escape = false;
            } else if (c == '\\') {
                escape = true;
            } else if (c == '"') {
                inString = false;
            }
            continue;
        }
        if (c == '"') {
            inString = true;
            out += c;
            continue;
        }
        if (c == '/' && i + 1 < text.size()) {
            if (text[i + 1] == '/') {
                while (i < text.size() && text[i] != '\n')
                    ++i;
                out += '\n';
                continue;
            }
            if (text[i + 1] == '*') {
                i += 2;
                while (i + 1 < text.size() && !(text[i] == '*' && text[i + 1] == '/'))
                    ++i;
                ++i;
                continue;
            }
        }
        out += c;
    }
    return out;
}

int countMarkdownEntries(const fs::path& dir, bool nestedSkill) {
    if (!fs::exists(dir))
        return 0;
    int n = 0;
    QDirIterator it(QString::fromStdString(dir.string()),
                    QStringList{"*.md"},
                    QDir::Files,
                    nestedSkill ? QDirIterator::Subdirectories : QDirIterator::NoIteratorFlags);
    while (it.hasNext()) {
        it.next();
        if (nestedSkill) {
            if (it.fileName() == "SKILL.md")
                ++n;
        } else {
            ++n;
        }
    }
    return n;
}

QVariantMap field(const QString& key, const QString& label, const QString& type,
                  const QString& help, const QString& placeholder = {},
                  const QStringList& options = {}) {
    QVariantMap m;
    m.insert(QStringLiteral("key"), key);
    m.insert(QStringLiteral("label"), label);
    m.insert(QStringLiteral("type"), type);
    m.insert(QStringLiteral("help"), help);
    m.insert(QStringLiteral("placeholder"), placeholder);
    if (!options.isEmpty())
        m.insert(QStringLiteral("options"), options);
    return m;
}

QString maskSecret(const QString& s) {
    if (s.size() <= 8)
        return s.isEmpty() ? QString{} : QStringLiteral("••••••••");
    return s.left(4) + QStringLiteral("…") + s.right(4);
}

} // namespace

std::optional<QVariantMap> ConfigParser::parseJsonFile(const fs::path& path) {
    QFile f(QString::fromStdString(path.string()));
    if (!f.open(QIODevice::ReadOnly))
        return std::nullopt;
    return parseJsonText(QString::fromUtf8(f.readAll()));
}

std::optional<QVariantMap> ConfigParser::parseJsonText(const QString& text, QString* error) {
    const QByteArray cleaned = stripJsonc(text).toUtf8();
    QJsonParseError err{};
    const QJsonDocument doc = QJsonDocument::fromJson(cleaned, &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject()) {
        if (error)
            *error = err.errorString();
        return std::nullopt;
    }
    return doc.object().toVariantMap();
}

QString ConfigParser::prettyJson(const QByteArray& data) {
    const QByteArray cleaned = stripJsonc(QString::fromUtf8(data)).toUtf8();
    QJsonParseError err{};
    const QJsonDocument doc = QJsonDocument::fromJson(cleaned, &err);
    if (err.error != QJsonParseError::NoError)
        return QString::fromUtf8(data);
    return QString::fromUtf8(doc.toJson(QJsonDocument::Indented));
}

QString ConfigParser::prettyMap(const QVariantMap& map) {
    return QString::fromUtf8(QJsonDocument(QJsonObject::fromVariantMap(map)).toJson(QJsonDocument::Indented));
}

QString ConfigParser::prettyValue(const QVariant& value) {
    if (value.metaType().id() == QMetaType::QVariantMap)
        return prettyMap(value.toMap());
    if (value.canConvert<QVariantList>())
        return QString::fromUtf8(QJsonDocument(QJsonArray::fromVariantList(value.toList())).toJson(QJsonDocument::Indented));
    return QString::fromUtf8(QJsonDocument::fromVariant(value).toJson(QJsonDocument::Indented));
}

bool ConfigParser::writeJsonFile(const fs::path& path, const QVariantMap& map) {
    fs::create_directories(path.parent_path());
    QFile f(QString::fromStdString(path.string()));
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return false;
    f.write(QJsonDocument(QJsonObject::fromVariantMap(map)).toJson(QJsonDocument::Indented));
    return true;
}

bool ConfigParser::writeJsonText(const fs::path& path, const QString& text, QString* error) {
    auto parsed = parseJsonText(text, error);
    if (!parsed)
        return false;
    return writeJsonFile(path, *parsed);
}

fs::path ConfigParser::findConfigFile(const fs::path& dir) {
    for (const auto& name : {"opencode.json", "opencode.jsonc"}) {
        const auto p = dir / name;
        if (fs::exists(p))
            return p;
    }
    return dir / "opencode.json";
}

QStringList ConfigParser::configFileNames() {
    return {"opencode.json", "opencode.jsonc", "tui.json", "tui.jsonc"};
}

QStringList ConfigParser::managedDirNames() {
    return {"agent", "agents", "command", "commands", "skill", "skills",
            "plugin", "plugins", "mode", "modes", "theme", "themes", "tool", "tools"};
}

ConfigSummary ConfigParser::summarizeDirectory(const fs::path& dir) {
    ConfigSummary s;
    const auto cfgPath = findConfigFile(dir);
    if (fs::exists(cfgPath)) {
        if (auto map = parseJsonFile(cfgPath)) {
            s.model = map->value(QStringLiteral("model")).toString();
            s.smallModel = map->value(QStringLiteral("small_model")).toString();
            s.defaultAgent = map->value(QStringLiteral("default_agent")).toString();
            s.providers = map->value(QStringLiteral("provider")).toMap().keys();
            s.providers.sort(Qt::CaseInsensitive);
            s.mcpServers = map->value(QStringLiteral("mcp")).toMap().keys();
            s.mcpServers.sort(Qt::CaseInsensitive);
            const auto pluginVal = map->value(QStringLiteral("plugin"));
            if (pluginVal.canConvert<QVariantList>()) {
                for (const auto& item : pluginVal.toList()) {
                    if (item.canConvert<QString>())
                        s.plugins << item.toString();
                    else if (item.canConvert<QVariantList>()) {
                        const auto arr = item.toList();
                        if (!arr.isEmpty())
                            s.plugins << arr.first().toString();
                    }
                }
            }
            s.agentCount += map->value(QStringLiteral("agent")).toMap().size();
            s.commandCount += map->value(QStringLiteral("command")).toMap().size();
        }
        QFile f(QString::fromStdString(cfgPath.string()));
        if (f.open(QIODevice::ReadOnly))
            s.rawPreview = prettyJson(f.readAll());
    }
    for (const auto& name : {"agent", "agents"})
        s.agentCount += countMarkdownEntries(dir / name, false);
    for (const auto& name : {"command", "commands"})
        s.commandCount += countMarkdownEntries(dir / name, false);
    for (const auto& name : {"skill", "skills"})
        s.skillCount += countMarkdownEntries(dir / name, true);
    s.hasTui = fs::exists(dir / "tui.json") || fs::exists(dir / "tui.jsonc");
    return s;
}

QVariantMap ConfigParser::loadConfigMap(const fs::path& dir) {
    const auto path = findConfigFile(dir);
    if (auto m = parseJsonFile(path))
        return *m;
    QVariantMap empty;
    empty.insert(QStringLiteral("$schema"), QStringLiteral("https://opencode.ai/config.json"));
    return empty;
}

QVariantMap ConfigParser::generalView(const QVariantMap& cfg) {
    QVariantMap m;
    m.insert(QStringLiteral("model"), cfg.value(QStringLiteral("model")).toString());
    m.insert(QStringLiteral("small_model"), cfg.value(QStringLiteral("small_model")).toString());
    m.insert(QStringLiteral("default_agent"), cfg.value(QStringLiteral("default_agent")).toString());
    m.insert(QStringLiteral("username"), cfg.value(QStringLiteral("username")).toString());
    m.insert(QStringLiteral("shell"), cfg.value(QStringLiteral("shell")).toString());
    m.insert(QStringLiteral("share"), cfg.value(QStringLiteral("share")).toString());
    m.insert(QStringLiteral("logLevel"), cfg.value(QStringLiteral("logLevel")).toString());
    const auto au = cfg.value(QStringLiteral("autoupdate"));
    if (au.metaType().id() == QMetaType::Bool)
        m.insert(QStringLiteral("autoupdate"), au.toBool() ? QStringLiteral("true") : QStringLiteral("false"));
    else
        m.insert(QStringLiteral("autoupdate"), au.toString());
    m.insert(QStringLiteral("snapshot"), cfg.contains(QStringLiteral("snapshot")) ? cfg.value(QStringLiteral("snapshot")).toBool() : true);
    m.insert(QStringLiteral("instructions"), cfg.value(QStringLiteral("instructions")).toStringList().join(QStringLiteral("\n")));
    m.insert(QStringLiteral("disabled_providers"), cfg.value(QStringLiteral("disabled_providers")).toStringList().join(QStringLiteral(", ")));
    m.insert(QStringLiteral("enabled_providers"), cfg.value(QStringLiteral("enabled_providers")).toStringList().join(QStringLiteral(", ")));
    return m;
}

QVariantMap ConfigParser::providerView(const QString& id, const QVariantMap& providerObj) {
    QVariantMap m;
    m.insert(QStringLiteral("id"), id);
    m.insert(QStringLiteral("npm"), providerObj.value(QStringLiteral("npm")).toString());
    m.insert(QStringLiteral("name"), providerObj.value(QStringLiteral("name")).toString());
    m.insert(QStringLiteral("api"), providerObj.value(QStringLiteral("api")).toString());
    const auto options = providerObj.value(QStringLiteral("options")).toMap();
    m.insert(QStringLiteral("apiKey"), options.value(QStringLiteral("apiKey")).toString());
    m.insert(QStringLiteral("apiKeyMasked"), maskSecret(options.value(QStringLiteral("apiKey")).toString()));
    m.insert(QStringLiteral("baseURL"), options.value(QStringLiteral("baseURL")).toString());
    m.insert(QStringLiteral("setCacheKey"), options.value(QStringLiteral("setCacheKey")).toBool());
    m.insert(QStringLiteral("timeout"), options.value(QStringLiteral("timeout")));
    m.insert(QStringLiteral("enterpriseUrl"), options.value(QStringLiteral("enterpriseUrl")).toString());
    const auto models = providerObj.value(QStringLiteral("models")).toMap();
    QStringList modelIds = models.keys();
    modelIds.sort(Qt::CaseInsensitive);
    m.insert(QStringLiteral("modelIds"), modelIds);
    m.insert(QStringLiteral("modelCount"), modelIds.size());
    m.insert(QStringLiteral("rawJson"), prettyMap(providerObj));
    m.insert(QStringLiteral("object"), providerObj);
    return m;
}

QVariantList ConfigParser::providersView(const QVariantMap& cfg) {
    QVariantList list;
    const auto providers = cfg.value(QStringLiteral("provider")).toMap();
    auto keys = providers.keys();
    keys.sort(Qt::CaseInsensitive);
    for (const auto& id : keys)
        list.push_back(providerView(id, providers.value(id).toMap()));
    return list;
}

QVariantMap ConfigParser::mcpServerView(const QString& id, const QVariantMap& serverObj) {
    QVariantMap m;
    m.insert(QStringLiteral("id"), id);
    m.insert(QStringLiteral("type"), serverObj.value(QStringLiteral("type")).toString());
    m.insert(QStringLiteral("enabled"), serverObj.contains(QStringLiteral("enabled"))
                                            ? serverObj.value(QStringLiteral("enabled")).toBool()
                                            : true);
    m.insert(QStringLiteral("url"), serverObj.value(QStringLiteral("url")).toString());
    m.insert(QStringLiteral("command"), serverObj.value(QStringLiteral("command")).toStringList().join(QStringLiteral(" ")));
    m.insert(QStringLiteral("cwd"), serverObj.value(QStringLiteral("cwd")).toString());
    m.insert(QStringLiteral("timeout"), serverObj.value(QStringLiteral("timeout")));
    m.insert(QStringLiteral("rawJson"), prettyMap(serverObj));
    m.insert(QStringLiteral("object"), serverObj);
    return m;
}

QVariantList ConfigParser::mcpView(const QVariantMap& cfg) {
    QVariantList list;
    const auto mcp = cfg.value(QStringLiteral("mcp")).toMap();
    auto keys = mcp.keys();
    keys.sort(Qt::CaseInsensitive);
    for (const auto& id : keys)
        list.push_back(mcpServerView(id, mcp.value(id).toMap()));
    return list;
}

QVariantList ConfigParser::pluginsView(const QVariantMap& cfg) {
    QVariantList list;
    for (const auto& item : cfg.value(QStringLiteral("plugin")).toList()) {
        QVariantMap m;
        if (item.canConvert<QString>()) {
            m.insert(QStringLiteral("spec"), item.toString());
            m.insert(QStringLiteral("hasOptions"), false);
        } else if (item.canConvert<QVariantList>()) {
            const auto arr = item.toList();
            m.insert(QStringLiteral("spec"), arr.isEmpty() ? QString{} : arr.first().toString());
            m.insert(QStringLiteral("hasOptions"), arr.size() > 1);
            if (arr.size() > 1)
                m.insert(QStringLiteral("optionsJson"), prettyValue(arr.at(1)));
        }
        list.push_back(m);
    }
    return list;
}

QVariantMap ConfigParser::applyGeneral(QVariantMap cfg, const QVariantMap& general) {
    auto setStr = [&](const char* key) {
        const QString k = QString::fromUtf8(key);
        const QString v = general.value(k).toString().trimmed();
        if (v.isEmpty())
            cfg.remove(k);
        else
            cfg.insert(k, v);
    };
    setStr("model");
    setStr("small_model");
    setStr("default_agent");
    setStr("username");
    setStr("shell");
    setStr("share");
    setStr("logLevel");

    const QString au = general.value(QStringLiteral("autoupdate")).toString().trimmed();
    if (au.isEmpty())
        cfg.remove(QStringLiteral("autoupdate"));
    else if (au == QStringLiteral("true") || au == QStringLiteral("false"))
        cfg.insert(QStringLiteral("autoupdate"), au == QStringLiteral("true"));
    else
        cfg.insert(QStringLiteral("autoupdate"), au);

    if (general.contains(QStringLiteral("snapshot")))
        cfg.insert(QStringLiteral("snapshot"), general.value(QStringLiteral("snapshot")).toBool());

    const auto instructions = general.value(QStringLiteral("instructions")).toString().split(QLatin1Char('\n'), Qt::SkipEmptyParts);
    if (instructions.isEmpty())
        cfg.remove(QStringLiteral("instructions"));
    else
        cfg.insert(QStringLiteral("instructions"), instructions);

    auto parseCsv = [](const QString& s) {
        QStringList out;
        for (const auto& part : s.split(QLatin1Char(','), Qt::SkipEmptyParts))
            out << part.trimmed();
        return out;
    };
    const auto disabled = parseCsv(general.value(QStringLiteral("disabled_providers")).toString());
    if (disabled.isEmpty())
        cfg.remove(QStringLiteral("disabled_providers"));
    else
        cfg.insert(QStringLiteral("disabled_providers"), disabled);
    const auto enabled = parseCsv(general.value(QStringLiteral("enabled_providers")).toString());
    if (enabled.isEmpty())
        cfg.remove(QStringLiteral("enabled_providers"));
    else
        cfg.insert(QStringLiteral("enabled_providers"), enabled);

    if (!cfg.contains(QStringLiteral("$schema")))
        cfg.insert(QStringLiteral("$schema"), QStringLiteral("https://opencode.ai/config.json"));
    return cfg;
}

QVariantMap ConfigParser::upsertProvider(QVariantMap cfg, const QString& id, const QVariantMap& provider) {
    auto providers = cfg.value(QStringLiteral("provider")).toMap();
    providers.insert(id, provider);
    cfg.insert(QStringLiteral("provider"), providers);
    return cfg;
}

QVariantMap ConfigParser::removeProvider(QVariantMap cfg, const QString& id) {
    auto providers = cfg.value(QStringLiteral("provider")).toMap();
    providers.remove(id);
    if (providers.isEmpty())
        cfg.remove(QStringLiteral("provider"));
    else
        cfg.insert(QStringLiteral("provider"), providers);
    return cfg;
}

QVariantMap ConfigParser::renameProvider(QVariantMap cfg, const QString& oldId, const QString& newId) {
    auto providers = cfg.value(QStringLiteral("provider")).toMap();
    if (!providers.contains(oldId) || newId.isEmpty())
        return cfg;
    const auto obj = providers.take(oldId);
    providers.insert(newId, obj);
    cfg.insert(QStringLiteral("provider"), providers);
    return cfg;
}

QVariantMap ConfigParser::upsertMcp(QVariantMap cfg, const QString& id, const QVariantMap& server) {
    auto mcp = cfg.value(QStringLiteral("mcp")).toMap();
    mcp.insert(id, server);
    cfg.insert(QStringLiteral("mcp"), mcp);
    return cfg;
}

QVariantMap ConfigParser::removeMcp(QVariantMap cfg, const QString& id) {
    auto mcp = cfg.value(QStringLiteral("mcp")).toMap();
    mcp.remove(id);
    if (mcp.isEmpty())
        cfg.remove(QStringLiteral("mcp"));
    else
        cfg.insert(QStringLiteral("mcp"), mcp);
    return cfg;
}

QVariantList ConfigParser::generalFieldMeta() {
    return {
        field("model", "主模型", "string", "格式 provider/model，如 anthropic/claude-sonnet-4-5", "provider/model-id"),
        field("small_model", "小模型", "string", "用于标题生成等轻量任务", "provider/model-id"),
        field("default_agent", "默认 Agent", "string", "必须是 primary agent，无效时回退 build", "build"),
        field("username", "显示用户名", "string", "对话中显示的用户名，默认系统用户"),
        field("shell", "Shell", "string", "终端与 bash 工具使用的 shell", "/bin/zsh"),
        field("share", "分享模式", "enum", "会话分享策略", {}, {"", "manual", "auto", "disabled"}),
        field("logLevel", "日志级别", "enum", "运行日志详细程度", {}, {"", "DEBUG", "INFO", "WARN", "ERROR"}),
        field("autoupdate", "自动更新", "enum", "true / false / notify", {}, {"", "true", "false", "notify"}),
        field("snapshot", "快照", "bool", "记录文件变更以便撤销，大仓库可关闭"),
        field("instructions", "额外指令文件", "multiline", "每行一个路径或 glob，会并入系统指令"),
        field("enabled_providers", "仅启用 Providers", "string", "逗号分隔白名单；设置后只加载这些 provider"),
        field("disabled_providers", "禁用 Providers", "string", "逗号分隔黑名单；优先级高于白名单"),
    };
}

QVariantList ConfigParser::providerFieldMeta() {
    return {
        field("id", "Provider ID", "string", "配置键名，模型引用形如 id/model", "my-provider"),
        field("npm", "SDK 包", "string", "AI SDK 兼容包，常见 @ai-sdk/openai-compatible", "@ai-sdk/openai-compatible"),
        field("name", "显示名", "string", "UI 中显示的名称（可选）"),
        field("api", "API 类型", "string", "provider 协议标识（可选）"),
        field("baseURL", "Base URL", "string", "OpenAI 兼容接口根地址", "https://api.example.com/v1"),
        field("apiKey", "API Key", "password", "密钥；可用 {env:VAR} 或 {file:path} 引用"),
        field("setCacheKey", "Prompt Cache Key", "bool", "为该 provider 启用 promptCacheKey"),
        field("timeout", "请求超时(ms)", "number", "完整请求超时；false 表示禁用"),
        field("models", "模型列表", "models", "在此 provider 下声明可用模型 id"),
    };
}

QVariantList ConfigParser::mcpFieldMeta() {
    return {
        field("id", "Server 名称", "string", "mcp 配置对象的键名"),
        field("type", "类型", "enum", "local=本地进程，remote=HTTP", {}, {"local", "remote"}),
        field("enabled", "启用", "bool", "false 可覆盖父配置禁用该服务器"),
        field("command", "启动命令", "string", "local：空格分隔的 command 数组", "npx -y @playwright/mcp"),
        field("url", "远程 URL", "string", "remote：MCP 服务地址"),
        field("cwd", "工作目录", "string", "local：进程 cwd"),
        field("timeout", "超时(ms)", "number", "MCP 请求超时，默认 5000"),
    };
}

} // namespace ocs
