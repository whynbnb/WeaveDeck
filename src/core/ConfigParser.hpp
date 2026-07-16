#pragma once

#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include <filesystem>
#include <optional>

namespace ocs {

namespace fs = std::filesystem;

struct ConfigSummary {
    QString model;
    QString smallModel;
    QString defaultAgent;
    QStringList providers;
    QStringList mcpServers;
    QStringList plugins;
    int agentCount = 0;
    int commandCount = 0;
    int skillCount = 0;
    bool hasTui = false;
    QString rawPreview;
};

class ConfigParser {
public:
    static std::optional<QVariantMap> parseJsonFile(const fs::path& path);
    static std::optional<QVariantMap> parseJsonText(const QString& text, QString* error = nullptr);
    static ConfigSummary summarizeDirectory(const fs::path& dir);
    static QString prettyJson(const QByteArray& data);
    static QString prettyMap(const QVariantMap& map);
    static QString prettyValue(const QVariant& value);
    static bool writeJsonFile(const fs::path& path, const QVariantMap& map);
    static bool writeJsonText(const fs::path& path, const QString& text, QString* error = nullptr);
    static fs::path findConfigFile(const fs::path& dir);
    static QStringList configFileNames();
    static QStringList managedDirNames();

    // Structured views for GUI
    static QVariantMap loadConfigMap(const fs::path& dir);
    static QVariantMap generalView(const QVariantMap& cfg);
    static QVariantList providersView(const QVariantMap& cfg);
    static QVariantMap providerView(const QString& id, const QVariantMap& providerObj);
    static QVariantList mcpView(const QVariantMap& cfg);
    static QVariantMap mcpServerView(const QString& id, const QVariantMap& serverObj);
    static QVariantList pluginsView(const QVariantMap& cfg);

    static QVariantMap applyGeneral(QVariantMap cfg, const QVariantMap& general);
    static QVariantMap upsertProvider(QVariantMap cfg, const QString& id, const QVariantMap& provider);
    static QVariantMap removeProvider(QVariantMap cfg, const QString& id);
    static QVariantMap renameProvider(QVariantMap cfg, const QString& oldId, const QString& newId);
    static QVariantMap upsertMcp(QVariantMap cfg, const QString& id, const QVariantMap& server);
    static QVariantMap removeMcp(QVariantMap cfg, const QString& id);

    // Field metadata for GUI labels / help
    static QVariantList generalFieldMeta();
    static QVariantList providerFieldMeta();
    static QVariantList mcpFieldMeta();
};

} // namespace ocs
