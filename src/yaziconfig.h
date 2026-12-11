#pragma once

#include <QFileSystemWatcher>
#include <QObject>
#include <QVariantList>

// yazi's yazi.toml: its own preset, with ~/.config/tiroir/yazi.toml read over
// it key by key the way yazi reads ~/.config/yazi/yazi.toml, and followed
// live. Only the settings Tiroir has ported are exposed; a value of the
// wrong kind, or a file that doesn't parse, leaves the preset's and says why
// in `error`.
class YaziConfig : public QObject {
    Q_OBJECT
    // [mgr] ratio: the parent, current and preview columns' shares.
    Q_PROPERTY(QVariantList ratio READ ratio NOTIFY changed)
    // [mgr] linemode: what each row shows after its name.
    Q_PROPERTY(QString linemode READ linemode NOTIFY changed)
    // [mgr] scrolloff: rows kept in sight above and below the cursor.
    Q_PROPERTY(int scrolloff READ scrolloff NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)

public:
    // Reads the yazi.toml in `configDir`, following it as it changes.
    explicit YaziConfig(const QString &configDir, QObject *parent = nullptr);

    // The one the app's windows share, reading $XDG_CONFIG_HOME/tiroir.
    static YaziConfig *instance();
    // Makes it the `YaziConfig` singleton of the `Tiroir` QML module.
    static void registerQml();

    QVariantList ratio() const { return m_ratio; }
    QString linemode() const { return m_linemode; }
    int scrolloff() const { return m_scrolloff; }
    QString error() const { return m_error; }

    // What yazi would open `path` with, from the user's own [open] rules and
    // [opener]s (the first rule that matches, its openers in order; none when
    // the user wrote none, so the desktop's default app does it). Each is a
    // map of `run`, `desc`, `block` and `orphan`. The preset's rules aren't
    // used: they send text to $EDITOR in a terminal, where Tiroir opens the
    // desktop's own editor.
    Q_INVOKABLE QVariantList openersFor(const QString &path) const;

signals:
    void changed();

private:
    void reload();

    QString m_path;
    QVariantList m_ratio;
    QString m_linemode;
    int m_scrolloff = 0;
    QString m_error;
    // The user's [open] rules (each a map of `mime`, `url` and `use`) and
    // [opener] tables (name to a list of openers), as written.
    QVariantList m_rules;
    QVariantMap m_openers;
    QFileSystemWatcher m_watcher;
};
