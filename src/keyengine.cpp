#include "keyengine.h"

#include <QCoreApplication>
#include <QGuiApplication>
#include <QKeyEvent>

// A key the engine takes must beat the window's Shortcuts. Qt asks the
// focused item first with a ShortcutOverride event, sent to that item rather
// than to the window, so only an application-wide filter sees it; accepting
// it there lets the key arrive as an ordinary key press, which the engine
// takes on the window itself. The press is taken on the window rather than
// here so application-wide filters installed earlier (InputMode's, which
// tells keyboard from mouse use) still see it.
class KeyEngine::OverrideFilter : public QObject {
public:
    explicit OverrideFilter(KeyEngine *engine) : QObject(engine), m_engine(engine) {}

protected:
    bool eventFilter(QObject *, QEvent *event) override {
        if (event->type() != QEvent::ShortcutOverride || !m_engine->m_enabled || !m_engine->m_window
            || QGuiApplication::focusWindow() != m_engine->m_window)
            return false;
        auto *key = static_cast<QKeyEvent *>(event);
        if (!m_engine->wants(KeyMap::keyName(key->key(), key->modifiers(), key->text())))
            return false;
        key->accept();
        return true;
    }

private:
    KeyEngine *m_engine;
};

KeyEngine::KeyEngine(QObject *parent) : QObject(parent), m_override(new OverrideFilter(this)) {
    if (QCoreApplication *app = QCoreApplication::instance())
        app->installEventFilter(m_override);
    setKeyMap(KeyMap::instance());
}

KeyEngine::~KeyEngine() {
    if (QCoreApplication *app = QCoreApplication::instance())
        app->removeEventFilter(m_override);
}

void KeyEngine::setKeyMap(KeyMap *keymap) {
    if (m_keymap)
        disconnect(m_keymap, nullptr, this, nullptr);
    m_keymap = keymap;
    if (m_keymap)
        connect(m_keymap, &KeyMap::changed, this, &KeyEngine::dismiss);
    dismiss();
}

void KeyEngine::setWindow(QWindow *window) {
    if (m_window == window)
        return;
    if (m_window)
        m_window->removeEventFilter(this);
    m_window = window;
    if (m_window)
        m_window->installEventFilter(this);
    dismiss();
    emit windowChanged();
}

void KeyEngine::setEnabled(bool enabled) {
    if (m_enabled == enabled)
        return;
    m_enabled = enabled;
    // A chord left unfinished when a dialog opens isn't finished by what's
    // typed into it.
    if (!enabled)
        dismiss();
    emit enabledChanged();
}

void KeyEngine::setLayer(const QString &layer) {
    if (m_layer == layer)
        return;
    m_layer = layer;
    dismiss();
    emit layerChanged();
}

void KeyEngine::setPassThrough(const QStringList &keys) {
    QStringList normal;
    for (const QString &key : keys)
        normal << KeyMap::normalizeKey(key);
    if (m_passThrough == normal)
        return;
    m_passThrough = normal;
    emit passThroughChanged();
}

QVariantList KeyEngine::candidates() const {
    QVariantList out;
    const qsizetype typed = m_typed.size();
    for (const Chord &c : m_candidates)
        out << QVariantMap{{"keys", c.on.mid(typed).join(' ')}, {"desc", c.desc}, {"run", c.run.join("; ")}};
    return out;
}

bool KeyEngine::wants(const QString &key) const {
    if (!m_enabled || key.isEmpty() || !m_keymap)
        return false;
    // An unfinished chord takes the next key, whatever it is, as yazi's
    // which-key does: a key no candidate goes on with just drops it.
    if (!m_typed.isEmpty())
        return true;
    if (m_passThrough.contains(key))
        return false;
    for (const Chord &c : m_keymap->chords(m_layer))
        if (c.on.first() == key)
            return true;
    return false;
}

bool KeyEngine::press(const QString &key) {
    if (!wants(key))
        return false;
    if (m_typed.isEmpty()) {
        // The first chord the key starts decides, as in yazi: one key runs,
        // more waits for the rest of every longer chord it starts.
        const QList<Chord> chords = m_keymap->chords(m_layer);
        for (const Chord &c : chords) {
            if (c.on.first() != key)
                continue;
            if (c.on.size() == 1) {
                run(c);
                return true;
            }
            for (const Chord &longer : chords)
                if (longer.on.size() > 1 && longer.on.first() == key)
                    m_candidates << longer;
            m_typed << key;
            emit pendingChanged();
            return true;
        }
        return false;
    }

    const qsizetype at = m_typed.size();
    m_candidates.removeIf([&](const Chord &c) { return c.on.size() <= at || c.on.at(at) != key; });
    m_typed << key;
    if (m_candidates.isEmpty()) {
        dismiss();
        return true;
    }
    if (m_candidates.size() == 1) {
        const Chord chord = m_candidates.first();
        dismiss();
        run(chord);
        return true;
    }
    for (const Chord &c : std::as_const(m_candidates)) {
        if (c.on.size() == m_typed.size()) {
            const Chord chord = c;
            dismiss();
            run(chord);
            return true;
        }
    }
    emit pendingChanged();
    return true;
}

void KeyEngine::dismiss() {
    if (m_typed.isEmpty() && m_candidates.isEmpty())
        return;
    m_typed.clear();
    m_candidates.clear();
    emit pendingChanged();
}

void KeyEngine::run(const Chord &chord) {
    QVariantList commands;
    for (const QString &line : chord.run)
        commands << KeyMap::parseCommand(line, m_layer);
    emit triggered(commands);
}

bool KeyEngine::eventFilter(QObject *watched, QEvent *event) {
    if (watched != m_window || event->type() != QEvent::KeyPress || !m_enabled)
        return false;
    auto *key = static_cast<QKeyEvent *>(event);
    return press(KeyMap::keyName(key->key(), key->modifiers(), key->text()));
}
