#pragma once

#include "core/ConfigParser.hpp"

#include <QObject>
#include <QString>
#include <QVariantList>
#include <filesystem>
#include <optional>
#include <vector>

namespace ocs {

namespace fs = std::filesystem;

struct Profile {
    QString id;
    QString name;
    QString description;
    QString color;
    QString icon;
    qint64 createdAt = 0;
    qint64 updatedAt = 0;
    bool isActive = false;
    bool isLiveMirror = false;
    ConfigSummary summary;
    fs::path directory;
};

class ProfileManager : public QObject {
    Q_OBJECT
public:
    explicit ProfileManager(QObject* parent = nullptr);

    void ensureLayout();
    void reload();
    [[nodiscard]] const std::vector<Profile>& profiles() const { return m_profiles; }
    [[nodiscard]] QString activeId() const { return m_activeId; }
    [[nodiscard]] std::optional<Profile> find(const QString& id) const;
    [[nodiscard]] QVariantList toVariantList() const;

    bool create(const QString& name, const QString& description, const QString& color,
                bool cloneLive, QString* error = nullptr);
    bool rename(const QString& id, const QString& name, QString* error = nullptr);
    bool setDescription(const QString& id, const QString& description, QString* error = nullptr);
    bool setColor(const QString& id, const QString& color, QString* error = nullptr);
    bool remove(const QString& id, QString* error = nullptr);
    bool duplicate(const QString& id, const QString& newName, QString* error = nullptr);
    bool activate(const QString& id, QString* error = nullptr);
    bool captureLiveAs(const QString& name, QString* error = nullptr);
    bool openInFinder(const QString& id, QString* error = nullptr);
    bool importFromPath(const QString& path, const QString& name, QString* error = nullptr);
    bool exportToPath(const QString& id, const QString& destDir, QString* error = nullptr);

    // Config editing
    [[nodiscard]] QVariantMap readConfig(const QString& id, QString* error = nullptr) const;
    bool writeConfig(const QString& id, const QVariantMap& cfg, QString* error = nullptr);
    bool writeConfigText(const QString& id, const QString& jsonText, QString* error = nullptr);
    [[nodiscard]] QString configText(const QString& id, QString* error = nullptr) const;
    bool updateGeneral(const QString& id, const QVariantMap& general, QString* error = nullptr);
    bool upsertProvider(const QString& id, const QString& providerId, const QVariantMap& provider,
                        QString* error = nullptr);
    bool removeProvider(const QString& id, const QString& providerId, QString* error = nullptr);
    bool renameProvider(const QString& id, const QString& oldProviderId, const QString& newProviderId,
                        QString* error = nullptr);
    bool upsertMcp(const QString& id, const QString& serverId, const QVariantMap& server,
                   QString* error = nullptr);
    bool removeMcp(const QString& id, const QString& serverId, QString* error = nullptr);
    bool syncActiveToLive(QString* error = nullptr);

signals:
    void changed();

private:
    struct Meta {
        QString id;
        QString name;
        QString description;
        QString color;
        QString icon;
        qint64 createdAt = 0;
        qint64 updatedAt = 0;
    };

    bool loadMeta(const fs::path& dir, Meta* out) const;
    bool saveMeta(const fs::path& dir, const Meta& meta) const;
    bool loadState();
    bool saveState() const;
    bool copyConfigTree(const fs::path& from, const fs::path& to, QString* error) const;
    bool replaceLiveWith(const fs::path& profileDir, QString* error) const;
    bool snapshotLiveInto(const fs::path& profileDir, QString* error) const;
    QString uniqueId(const QString& name) const;
    fs::path profileDir(const QString& id) const;
    Profile buildProfile(const Meta& meta, bool isActive) const;

    std::vector<Profile> m_profiles;
    QString m_activeId;
};

} // namespace ocs
