#pragma once

#include "core/ProfileManager.hpp"

#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

namespace ocs {

class AppController : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList profiles READ profiles NOTIFY profilesChanged)
    Q_PROPERTY(QString activeId READ activeId NOTIFY profilesChanged)
    Q_PROPERTY(QString livePath READ livePath CONSTANT)
    Q_PROPERTY(QString profilesPath READ profilesPath CONSTANT)
    Q_PROPERTY(QString statusMessage READ statusMessage NOTIFY statusMessageChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString selectedId READ selectedId WRITE setSelectedId NOTIFY selectedIdChanged)
    Q_PROPERTY(QVariantMap selectedProfile READ selectedProfile NOTIFY selectedIdChanged)
    Q_PROPERTY(QString searchText READ searchText WRITE setSearchText NOTIFY searchTextChanged)

    // Editor document for selected profile
    Q_PROPERTY(QVariantMap general READ general NOTIFY configChanged)
    Q_PROPERTY(QVariantList providers READ providers NOTIFY configChanged)
    Q_PROPERTY(QVariantList mcpServers READ mcpServers NOTIFY configChanged)
    Q_PROPERTY(QVariantList plugins READ plugins NOTIFY configChanged)
    Q_PROPERTY(QString rawConfig READ rawConfig NOTIFY configChanged)
    Q_PROPERTY(QVariantList generalFields READ generalFields CONSTANT)
    Q_PROPERTY(QVariantList providerFields READ providerFields CONSTANT)
    Q_PROPERTY(QVariantList mcpFields READ mcpFields CONSTANT)
    Q_PROPERTY(QString editorSection READ editorSection WRITE setEditorSection NOTIFY editorSectionChanged)
    Q_PROPERTY(QString selectedProviderId READ selectedProviderId WRITE setSelectedProviderId NOTIFY selectedProviderIdChanged)
    Q_PROPERTY(QVariantMap selectedProvider READ selectedProvider NOTIFY selectedProviderIdChanged)
    Q_PROPERTY(QString selectedMcpId READ selectedMcpId WRITE setSelectedMcpId NOTIFY selectedMcpIdChanged)
    Q_PROPERTY(QVariantMap selectedMcp READ selectedMcp NOTIFY selectedMcpIdChanged)
    Q_PROPERTY(QString editMode READ editMode WRITE setEditMode NOTIFY editModeChanged)

public:
    explicit AppController(QObject* parent = nullptr);

    [[nodiscard]] QVariantList profiles() const;
    [[nodiscard]] QString activeId() const;
    [[nodiscard]] QString livePath() const;
    [[nodiscard]] QString profilesPath() const;
    [[nodiscard]] QString statusMessage() const { return m_status; }
    [[nodiscard]] bool busy() const { return m_busy; }
    [[nodiscard]] QString selectedId() const { return m_selectedId; }
    [[nodiscard]] QVariantMap selectedProfile() const;
    [[nodiscard]] QString searchText() const { return m_search; }

    [[nodiscard]] QVariantMap general() const { return m_general; }
    [[nodiscard]] QVariantList providers() const { return m_providers; }
    [[nodiscard]] QVariantList mcpServers() const { return m_mcp; }
    [[nodiscard]] QVariantList plugins() const { return m_plugins; }
    [[nodiscard]] QString rawConfig() const { return m_raw; }
    [[nodiscard]] QVariantList generalFields() const;
    [[nodiscard]] QVariantList providerFields() const;
    [[nodiscard]] QVariantList mcpFields() const;
    [[nodiscard]] QString editorSection() const { return m_section; }
    [[nodiscard]] QString selectedProviderId() const { return m_providerId; }
    [[nodiscard]] QVariantMap selectedProvider() const;
    [[nodiscard]] QString selectedMcpId() const { return m_mcpId; }
    [[nodiscard]] QVariantMap selectedMcp() const;
    [[nodiscard]] QString editMode() const { return m_editMode; }

    void setSelectedId(const QString& id);
    void setSearchText(const QString& text);
    void setEditorSection(const QString& section);
    void setSelectedProviderId(const QString& id);
    void setSelectedMcpId(const QString& id);
    void setEditMode(const QString& mode);

    Q_INVOKABLE void refresh();
    Q_INVOKABLE bool createProfile(const QString& name, const QString& description,
                                   const QString& color, bool cloneLive);
    Q_INVOKABLE bool activateProfile(const QString& id);
    Q_INVOKABLE bool deleteProfile(const QString& id);
    Q_INVOKABLE bool duplicateProfile(const QString& id, const QString& newName);
    Q_INVOKABLE bool renameProfile(const QString& id, const QString& name);
    Q_INVOKABLE bool updateDescription(const QString& id, const QString& description);
    Q_INVOKABLE bool updateColor(const QString& id, const QString& color);
    Q_INVOKABLE bool captureLive(const QString& name);
    Q_INVOKABLE bool openProfileFolder(const QString& id);
    Q_INVOKABLE bool openLiveFolder();
    Q_INVOKABLE bool importFolder(const QString& path, const QString& name);
    Q_INVOKABLE bool exportProfile(const QString& id, const QString& destDir);
    Q_INVOKABLE QString shellHint(const QString& id) const;
    Q_INVOKABLE QVariantMap liveSummary() const;

    // Editor API
    Q_INVOKABLE void reloadConfig();
    Q_INVOKABLE bool saveGeneral(const QVariantMap& general);
    Q_INVOKABLE bool saveRawConfig(const QString& jsonText);
    Q_INVOKABLE bool saveProviderGui(const QString& providerId, const QVariantMap& form,
                                     const QString& modelsText);
    Q_INVOKABLE bool saveProviderJson(const QString& providerId, const QString& jsonText);
    Q_INVOKABLE bool addProvider(const QString& providerId);
    Q_INVOKABLE bool deleteProvider(const QString& providerId);
    Q_INVOKABLE bool renameProvider(const QString& oldId, const QString& newId);
    Q_INVOKABLE bool saveMcpGui(const QString& serverId, const QVariantMap& form);
    Q_INVOKABLE bool saveMcpJson(const QString& serverId, const QString& jsonText);
    Q_INVOKABLE bool addMcp(const QString& serverId, const QString& type);
    Q_INVOKABLE bool deleteMcp(const QString& serverId);
    Q_INVOKABLE QString fieldHelp(const QString& section, const QString& key) const;

signals:
    void profilesChanged();
    void statusMessageChanged();
    void busyChanged();
    void selectedIdChanged();
    void searchTextChanged();
    void toast(const QString& message, const QString& level);
    void configChanged();
    void editorSectionChanged();
    void selectedProviderIdChanged();
    void selectedMcpIdChanged();
    void editModeChanged();

private:
    void setStatus(const QString& msg);
    void setBusy(bool b);
    void toastOk(const QString& msg);
    void toastErr(const QString& msg);
    void loadEditorDocument();
    QVariantMap buildProviderObject(const QVariantMap& form, const QString& modelsText,
                                    const QVariantMap& existing) const;
    QVariantMap buildMcpObject(const QVariantMap& form, const QVariantMap& existing) const;

    ProfileManager m_manager;
    QString m_status;
    QString m_selectedId;
    QString m_search;
    bool m_busy = false;

    QVariantMap m_cfg;
    QVariantMap m_general;
    QVariantList m_providers;
    QVariantList m_mcp;
    QVariantList m_plugins;
    QString m_raw;
    QString m_section = QStringLiteral("overview");
    QString m_providerId;
    QString m_mcpId;
    QString m_editMode = QStringLiteral("gui"); // gui | json
};

} // namespace ocs
