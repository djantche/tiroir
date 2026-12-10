#pragma once

#include <QList>
#include <QObject>
#include <QPointer>
#include <QStringList>
#include <QVariantList>
#include <QWindow>

#include "keymap.h"

// Routes a window's keys through yazi's keymap, the way yazi's router does:
// a key that starts a chord of one key runs its commands; a key that starts
// longer chords waits for the next (and `candidates` lists them for the
// which-key popup) until one chord is left or one is complete. While it is
// enabled, a key the keymap binds goes to it before any of the window's
// Shortcuts or items; anything else goes on as usual.
class KeyEngine : public QObject {
    Q_OBJECT
    Q_PROPERTY(QWindow *window READ window WRITE setWindow NOTIFY windowChanged)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(QString layer READ layer WRITE setLayer NOTIFY layerChanged)
    Q_PROPERTY(QStringList passThrough READ passThrough WRITE setPassThrough NOTIFY passThroughChanged)
    Q_PROPERTY(QString pending READ pending NOTIFY pendingChanged)
    Q_PROPERTY(QVariantList candidates READ candidates NOTIFY pendingChanged)

public:
    explicit KeyEngine(QObject *parent = nullptr);
    ~KeyEngine() override;

    // Which keymap it reads; KeyMap::instance() unless a test gives another.
    void setKeyMap(KeyMap *keymap);

    QWindow *window() const { return m_window; }
    void setWindow(QWindow *window);
    bool enabled() const { return m_enabled; }
    void setEnabled(bool enabled);
    QString layer() const { return m_layer; }
    void setLayer(const QString &layer);
    // Keys left to the window even though the keymap binds them, such as the
    // arrows in Folio's grid, which move in two directions.
    QStringList passThrough() const { return m_passThrough; }
    void setPassThrough(const QStringList &keys);

    // The keys of an unfinished chord so far ("g"), and the chords it can
    // still become: {keys: what's left to press, desc, run}.
    QString pending() const { return m_typed.join(' '); }
    QVariantList candidates() const;

    // Whether `key` (in yazi's notation) is one it would take now.
    Q_INVOKABLE bool wants(const QString &key) const;
    // Presses `key` (in yazi's notation), as a key press does; returns
    // whether it was taken.
    Q_INVOKABLE bool press(const QString &key);
    // Drops an unfinished chord.
    Q_INVOKABLE void dismiss();

signals:
    void windowChanged();
    void enabledChanged();
    void layerChanged();
    void passThroughChanged();
    void pendingChanged();
    // The commands a chord runs, each as KeyMap::parseCommand gives it.
    void triggered(const QVariantList &commands);

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    class OverrideFilter;
    void run(const Chord &chord);

    QPointer<QWindow> m_window;
    QPointer<KeyMap> m_keymap;
    bool m_enabled = true;
    QString m_layer = QStringLiteral("mgr");
    QStringList m_passThrough;
    QStringList m_typed;
    QList<Chord> m_candidates;
    OverrideFilter *m_override = nullptr;
};
