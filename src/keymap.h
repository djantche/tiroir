#pragma once

#include <QFileSystemWatcher>
#include <QHash>
#include <QList>
#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

// One entry of a yazi keymap: the keys in yazi's notation ("g", "<C-a>"),
// the commands they run in order, and what they do, for the help and the
// which-key popup.
struct Chord {
    QStringList on;
    QStringList run;
    QString desc;
};

// yazi's keymap, layer by layer (mgr, tasks, spot, pick, input, confirm,
// help, cmp): its own preset, with ~/.config/tiroir/keymap.toml read over it
// the way yazi reads ~/.config/yazi/keymap.toml (a layer's `keymap` replaces
// the preset's, `prepend_keymap` goes first and `append_keymap` last), and
// followed live. A file that doesn't parse leaves the preset in place and
// says why in `error`.
class KeyMap : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString error READ error NOTIFY changed)

public:
    // Reads the keymap.toml in `configDir`, following it as it changes.
    explicit KeyMap(const QString &configDir, QObject *parent = nullptr);

    // The one the app's windows share, reading $XDG_CONFIG_HOME/tiroir.
    static KeyMap *instance();
    // Makes it the `KeyMap` singleton of the `Tiroir` QML module.
    static void registerQml();

    QList<Chord> chords(const QString &layer) const { return m_layers.value(layer); }
    // A layer's chords for QML: {keys: "g h", on: ["g", "h"], run: "cd ~", desc}.
    Q_INVOKABLE QVariantList bindings(const QString &layer) const;
    QString error() const { return m_error; }
    QString path() const { return m_path; }

    // A key as yazi writes it, in its one canonical form ("<c-A>" and "<C-S-a>"
    // are both "<C-A>", "<Space>" stays "<Space>"), or empty when it isn't one.
    static QString normalizeKey(const QString &key);
    // The key a press stands for, in the same form: Shift+G is "G", Ctrl+D is
    // "<C-d>", Shift+Enter is "<S-Enter>". Empty for a modifier alone.
    static QString keyName(int key, Qt::KeyboardModifiers modifiers, const QString &text);
    // A command as yazi writes it ("sort mtime --reverse=yes", "tasks:show")
    // taken apart: {name, layer, args: [positional], opts: {named}, run}.
    // `layer` is the chord's own unless the command names another.
    static QVariantMap parseCommand(const QString &run, const QString &layer);

signals:
    void changed();

private:
    void reload();

    QString m_path;
    QHash<QString, QList<Chord>> m_layers;
    QString m_error;
    QFileSystemWatcher m_watcher;
};
