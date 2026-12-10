#include "keymap.h"

#include "pathwatch.h"

#include <QCoreApplication>
#include <QFile>
#include <QQmlEngine>
#include <QSet>
#include <QStandardPaths>

#include <toml++/toml.hpp>

#include <string_view>

namespace {

// The layers a keymap has, as yazi names them.
const QStringList kLayers = {"mgr", "tasks", "spot", "pick", "input", "confirm", "help", "cmp"};

// The keys yazi names in angle brackets, lowercased, and how it writes them.
const QHash<QString, QString> &namedKeys() {
    static const QHash<QString, QString> names = [] {
        QHash<QString, QString> h{
            {"space", "Space"},   {"backspace", "Backspace"}, {"enter", "Enter"},   {"left", "Left"},
            {"right", "Right"},   {"up", "Up"},               {"down", "Down"},     {"home", "Home"},
            {"end", "End"},       {"pageup", "PageUp"},       {"pagedown", "PageDown"},
            {"tab", "Tab"},       {"delete", "Delete"},       {"insert", "Insert"}, {"esc", "Esc"},
        };
        for (int i = 1; i <= 19; ++i)
            h.insert(QStringLiteral("f%1").arg(i), QStringLiteral("F%1").arg(i));
        return h;
    }();
    return names;
}

// A key taken apart: either a character or one of the named keys.
struct Key {
    QChar ch;
    QString named;
    bool shift = false;
    bool ctrl = false;
    bool alt = false;
    bool super = false;
};

// Whether a character can only be typed with Shift held, so Shift isn't
// written for it: "G", "?", "~" rather than "<S-g>".
bool impliesShift(QChar c) {
    return c.isUpper() || (!c.isLetterOrNumber() && !c.isSpace());
}

// yazi's Display for a key: a plain character as itself, anything else in
// angle brackets with its modifiers in the order D, C, A, S.
QString format(const Key &k) {
    const bool isChar = k.named.isEmpty();
    if (isChar && !k.ctrl && !k.alt && !k.super && (!k.shift || impliesShift(k.ch)))
        return k.ch == ' ' ? QStringLiteral("<Space>") : QString(k.ch);
    QString out = QStringLiteral("<");
    if (k.super)
        out += "D-";
    if (k.ctrl)
        out += "C-";
    if (k.alt)
        out += "A-";
    if (k.shift && !(isChar && impliesShift(k.ch)))
        out += "S-";
    out += isChar ? (k.ch == ' ' ? QStringLiteral("Space") : QString(k.ch)) : k.named;
    return out + '>';
}

QString errorAt(const QString &path, const toml::source_region &where, const QString &what) {
    return QStringLiteral("%1:%2: %3").arg(path).arg(where.begin.line).arg(what);
}

QString text(const toml::node &node) {
    const std::string_view s = node.value<std::string_view>().value_or(std::string_view{});
    return QString::fromUtf8(s.data(), qsizetype(s.size()));
}

// A string, or an array of strings, as a list. False when it is neither.
bool strings(const toml::node *node, QStringList *out) {
    out->clear();
    if (!node)
        return false;
    if (node->is_string()) {
        *out << text(*node);
        return true;
    }
    const toml::array *array = node->as_array();
    if (!array)
        return false;
    for (const toml::node &item : *array) {
        if (!item.is_string())
            return false;
        *out << text(item);
    }
    return true;
}

// A layer's array of chords (`keymap`, `prepend_keymap` or `append_keymap`).
bool readChords(const toml::node *node, const QString &path, QList<Chord> *out, QString *error) {
    out->clear();
    if (!node)
        return true;
    const toml::array *array = node->as_array();
    if (!array) {
        *error = errorAt(path, node->source(), QStringLiteral("a keymap is a list of { on, run, desc }"));
        return false;
    }
    for (const toml::node &item : *array) {
        const toml::table *entry = item.as_table();
        if (!entry) {
            *error = errorAt(path, item.source(), QStringLiteral("a keymap entry is { on, run, desc }"));
            return false;
        }
        Chord chord;
        QStringList on;
        if (!strings(entry->get("on"), &on) || on.isEmpty()) {
            *error = errorAt(path, item.source(), QStringLiteral("`on` is a key or a list of keys"));
            return false;
        }
        for (const QString &key : on) {
            const QString normal = KeyMap::normalizeKey(key);
            if (normal.isEmpty()) {
                *error = errorAt(path, item.source(), QStringLiteral("unknown key: %1").arg(key));
                return false;
            }
            chord.on << normal;
        }
        if (!strings(entry->get("run"), &chord.run) || chord.run.isEmpty()) {
            *error = errorAt(path, item.source(), QStringLiteral("`run` is a command or a list of commands"));
            return false;
        }
        if (const toml::node *desc = entry->get("desc"))
            chord.desc = text(*desc);
        *out << chord;
    }
    return true;
}

// The first two keys of a chord, which is what yazi compares when it drops a
// preset chord in favor of a prepended one.
QString lead(const Chord &chord) {
    return chord.on.mid(0, 2).join(' ');
}

struct Parsed {
    // Per layer: whether `keymap` was given, and the three lists.
    struct Layer {
        bool hasKeymap = false;
        QList<Chord> keymap, prepend, append;
    };
    QHash<QString, Layer> layers;
};

bool parse(const QByteArray &source, const QString &path, Parsed *out, QString *error) {
    toml::table root;
    try {
        root = toml::parse(std::string_view(source.constData(), size_t(source.size())), path.toStdString());
    } catch (const toml::parse_error &e) {
        *error = errorAt(path, e.source(), QString::fromUtf8(e.description().data(), qsizetype(e.description().size())));
        return false;
    }
    for (const QString &name : kLayers) {
        const toml::table *section = root.get_as<toml::table>(name.toStdString());
        if (!section)
            continue;
        Parsed::Layer layer;
        layer.hasKeymap = section->contains("keymap");
        if (!readChords(section->get("keymap"), path, &layer.keymap, error)
            || !readChords(section->get("prepend_keymap"), path, &layer.prepend, error)
            || !readChords(section->get("append_keymap"), path, &layer.append, error))
            return false;
        out->layers.insert(name, layer);
    }
    return true;
}

// Words as a shell splits them, the way yazi reads a command: spaces apart,
// '…' taken as it is, "…" and bare words with \ escaping the next character.
QStringList shellWords(const QString &line) {
    QStringList words;
    QString word;
    bool inWord = false;
    QChar quote;
    for (qsizetype i = 0; i < line.size(); ++i) {
        const QChar c = line.at(i);
        if (quote == '\'') {
            if (c == '\'')
                quote = QChar();
            else
                word += c;
        } else if (c == '\\' && i + 1 < line.size()) {
            word += line.at(++i);
            inWord = true;
        } else if (quote == '"') {
            if (c == '"')
                quote = QChar();
            else
                word += c;
        } else if (c == '\'' || c == '"') {
            quote = c;
            inWord = true;
        } else if (c.isSpace()) {
            if (inWord)
                words << word;
            word.clear();
            inWord = false;
        } else {
            word += c;
            inWord = true;
        }
    }
    if (inWord)
        words << word;
    return words;
}

}  // namespace

KeyMap::KeyMap(const QString &configDir, QObject *parent)
    : QObject(parent), m_path(configDir + "/keymap.toml") {
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, &KeyMap::reload);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &KeyMap::reload);
    reload();
}

KeyMap *KeyMap::instance() {
    static KeyMap *shared = new KeyMap(
        QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/tiroir", qApp);
    return shared;
}

void KeyMap::registerQml() {
    qmlRegisterSingletonType<KeyMap>("Tiroir", 1, 0, "KeyMap", [](QQmlEngine *, QJSEngine *) -> QObject * {
        QQmlEngine::setObjectOwnership(instance(), QQmlEngine::CppOwnership);
        return instance();
    });
}

void KeyMap::reload() {
    // An editor saves by replacing the file, so the watch is re-armed every
    // time, on the folder as well, so a keymap.toml made later is seen.
    armPathWatch(m_watcher, {m_path}, true);

    Parsed preset, extras;
    QString error;
    for (const auto &[file, into] : {std::pair{QStringLiteral(":/keymap-default.toml"), &preset},
                                     std::pair{QStringLiteral(":/keymap-tiroir.toml"), &extras}}) {
        QFile builtIn(file);
        if (!builtIn.open(QIODevice::ReadOnly) || !parse(builtIn.readAll(), file, into, &error))
            qFatal("tiroir: the built-in keymap doesn't load: %s", qPrintable(error));
    }

    Parsed user;
    QFile userFile(m_path);
    if (userFile.exists()) {
        if (!userFile.open(QIODevice::ReadOnly))
            error = QStringLiteral("%1: %2").arg(m_path, userFile.errorString());
        else if (!parse(userFile.readAll(), m_path, &user, &error))
            user = {};
    }

    // As yazi mixes them: what's prepended first, then the keymap less the
    // chords a prepended one replaces, then what's appended less the chords
    // the keymap already has.
    const auto merge = [](const QList<Chord> &base, const Parsed::Layer &mine) {
        const QList<Chord> keymap = mine.hasKeymap ? mine.keymap : base;
        QSet<QString> prepended, kept;
        QList<Chord> chords = mine.prepend;
        for (const Chord &c : mine.prepend)
            prepended.insert(lead(c));
        for (const Chord &c : keymap) {
            kept.insert(lead(c));
            if (!prepended.contains(lead(c)))
                chords << c;
        }
        for (const Chord &c : mine.append)
            if (!kept.contains(lead(c)))
                chords << c;
        return chords;
    };
    // yazi's preset, Tiroir's own keys over it, then the user's over both
    // (a user's `keymap` replaces the two).
    QHash<QString, QList<Chord>> layers;
    for (const QString &name : kLayers)
        layers.insert(name, merge(merge(preset.layers.value(name).keymap, extras.layers.value(name)),
                                  user.layers.value(name)));

    // Unchanged layers aren't announced, as an editor's save often touches
    // the file more than once.
    bool same = error == m_error && layers.size() == m_layers.size();
    for (auto it = layers.cbegin(); same && it != layers.cend(); ++it) {
        const QList<Chord> old = m_layers.value(it.key());
        same = old.size() == it->size();
        for (qsizetype i = 0; same && i < old.size(); ++i)
            same = old[i].on == it->at(i).on && old[i].run == it->at(i).run && old[i].desc == it->at(i).desc;
    }
    if (same)
        return;
    m_layers = layers;
    m_error = error;
    if (!error.isEmpty())
        qWarning().noquote() << "tiroir: keymap:" << error;
    emit changed();
}

QVariantList KeyMap::bindings(const QString &layer) const {
    QVariantList out;
    for (const Chord &c : m_layers.value(layer))
        out << QVariantMap{{"keys", c.on.join(' ')}, {"on", c.on}, {"run", c.run.join("; ")}, {"desc", c.desc}};
    return out;
}

QString KeyMap::normalizeKey(const QString &key) {
    if (key.isEmpty())
        return {};
    Key k;
    if (!key.startsWith('<') || !key.endsWith('>') || key.size() < 3) {
        k.ch = key.at(0);
        k.shift = k.ch.isUpper();
        return format(k);
    }
    // Split after every '-' the way Rust's split_inclusive does, so "<C-->"
    // is "C-" then "-".
    const QString inner = key.mid(1, key.size() - 2);
    QStringList parts;
    for (qsizetype from = 0; from < inner.size();) {
        const qsizetype dash = inner.indexOf('-', from);
        const qsizetype end = dash < 0 ? inner.size() : dash + 1;
        parts << inner.mid(from, end - from);
        from = end;
    }
    for (qsizetype i = 0; i < parts.size(); ++i) {
        const QString lower = parts[i].toLower();
        if (lower == "s-")
            k.shift = true;
        else if (lower == "c-")
            k.ctrl = true;
        else if (lower == "a-")
            k.alt = true;
        else if (lower == "d-")
            k.super = true;
        else if (namedKeys().contains(lower)) {
            if (lower == "space")
                k.ch = ' ';
            else
                k.named = namedKeys().value(lower);
        } else if (i == parts.size() - 1) {
            const QChar c = parts[i].at(0);
            k.shift = k.shift || c.isUpper();
            k.ch = k.shift ? c.toUpper() : c;
        } else {
            return {};
        }
    }
    if (k.ch.isNull() && k.named.isEmpty())
        return {};
    return format(k);
}

QString KeyMap::keyName(int key, Qt::KeyboardModifiers modifiers, const QString &text) {
    switch (key) {
    case Qt::Key_Shift: case Qt::Key_Control: case Qt::Key_Alt: case Qt::Key_AltGr: case Qt::Key_Meta:
    case Qt::Key_Super_L: case Qt::Key_Super_R: case Qt::Key_Hyper_L: case Qt::Key_Hyper_R:
    case Qt::Key_CapsLock: case Qt::Key_NumLock: case Qt::Key_ScrollLock: case Qt::Key_unknown:
        return {};
    default:
        break;
    }
    Key k;
    k.shift = modifiers & Qt::ShiftModifier;
    k.ctrl = modifiers & Qt::ControlModifier;
    k.alt = modifiers & Qt::AltModifier;
    k.super = modifiers & Qt::MetaModifier;

    static const QHash<int, QString> named = [] {
        QHash<int, QString> h{
            {Qt::Key_Escape, "Esc"},       {Qt::Key_Tab, "Tab"},           {Qt::Key_Backtab, "Tab"},
            {Qt::Key_Backspace, "Backspace"}, {Qt::Key_Return, "Enter"},   {Qt::Key_Enter, "Enter"},
            {Qt::Key_Delete, "Delete"},    {Qt::Key_Insert, "Insert"},     {Qt::Key_Home, "Home"},
            {Qt::Key_End, "End"},          {Qt::Key_Left, "Left"},         {Qt::Key_Right, "Right"},
            {Qt::Key_Up, "Up"},            {Qt::Key_Down, "Down"},         {Qt::Key_PageUp, "PageUp"},
            {Qt::Key_PageDown, "PageDown"},
        };
        for (int i = 1; i <= 19; ++i)
            h.insert(Qt::Key_F1 + i - 1, QStringLiteral("F%1").arg(i));
        return h;
    }();
    if (const auto it = named.constFind(key); it != named.cend()) {
        k.named = *it;
        // Shift+Tab arrives as Backtab, Shift held or not.
        if (key == Qt::Key_Backtab)
            k.shift = true;
        return format(k);
    }
    if (key == Qt::Key_Space) {
        k.ch = ' ';
        return format(k);
    }
    // Typed as a character: what was typed, which already has Shift (and the
    // layout) applied, so Shift is only kept where the character implies it.
    if (!k.ctrl && !k.alt && !k.super && !text.isEmpty() && text.at(0).isPrint()) {
        k.ch = text.at(0);
        k.shift = impliesShift(k.ch);
        return format(k);
    }
    // With Ctrl or Alt the text is a control code or nothing, so the key is
    // read from its code: a letter in its case, anything else as it is.
    if (key > 0x20 && key < 0x7f) {
        const QChar c(key);
        k.ch = c.isLetter() ? (k.shift ? c.toUpper() : c.toLower()) : c;
        return format(k);
    }
    if (!text.isEmpty() && text.at(0).isPrint()) {
        k.ch = text.at(0);
        return format(k);
    }
    return {};
}

QVariantMap KeyMap::parseCommand(const QString &run, const QString &layer) {
    const QStringList words = shellWords(run);
    QVariantMap command{{"run", run}, {"layer", layer}, {"name", QString()},
                        {"args", QStringList()}, {"opts", QVariantMap()}};
    if (words.isEmpty())
        return command;
    QString name = words.first();
    // "tasks:show" runs `show` in the tasks layer.
    if (const qsizetype colon = name.indexOf(':'); colon > 0) {
        command["layer"] = name.left(colon);
        name = name.mid(colon + 1);
    }
    command["name"] = name;
    QStringList args;
    QVariantMap opts;
    bool onlyArgs = false;
    for (qsizetype i = 1; i < words.size(); ++i) {
        const QString &w = words[i];
        if (!onlyArgs && w == "--") {
            onlyArgs = true;
        } else if (!onlyArgs && w.startsWith("--") && w.size() > 2) {
            const qsizetype eq = w.indexOf('=');
            if (eq > 2)
                opts.insert(w.mid(2, eq - 2), w.mid(eq + 1));
            else
                opts.insert(w.mid(2), true);
        } else {
            args << w;
        }
    }
    command["args"] = args;
    command["opts"] = opts;
    return command;
}
