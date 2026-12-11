#pragma once

#include <QList>
#include <QObject>
#include <QPointer>
#include <QQmlComponent>
#include <QQuickItem>
#include <QQuickWindow>

class Backend;
class FileOps;
class Places;
class Plugins;
class QQmlContext;
class QQmlEngine;

// Tiroir's windows, all in one process. Each has its own folder, history,
// preview and file work (a Backend and a FileOps); they share the theme,
// the sidebar, the thumbnail cache and the compiled interface, so Ctrl+N
// opens a window in the time it takes to draw one rather than to start an
// app.
class Windows : public QObject {
    Q_OBJECT

public:
    explicit Windows(QQmlEngine *engine, Plugins *plugins, Places *places = nullptr, QObject *parent = nullptr);
    ~Windows() override;

    // Accepts a path, a file:// URI (how launchers and xdg-open pass folders),
    // or nothing for home. A file (or dangling symlink) opens its folder with
    // the entry selected.
    static QString startPath(const QString &arg, QString *select);

    // Opens a window on a folder, or on a file's folder with it selected;
    // with a `chooser`, a file chooser's window, answering it (and attached as
    // transient-for `parentWindow` when given). Null if the interface failed
    // to load (the errors are on stderr).
    Backend *open(const QString &folder, const QString &select = {}, QObject *chooser = nullptr,
                  const QString &parentWindow = {});

    // The most recently opened window.
    Backend *latest() const;

    // yazi's tabs: another pane for `window`, inside `parent`, with its own
    // folder, history, selection and file work, as a window's own pane has.
    // Null if it failed to load.
    Q_INVOKABLE QQuickItem *newTab(QQuickWindow *window, QQuickItem *parent);
    // Closes a pane newTab() made. Its file work goes on until it's done.
    Q_INVOKABLE void closeTab(QQuickWindow *window, QQuickItem *tab);

private:
    struct Pane {
        QPointer<QObject> item;
        Backend *backend = nullptr;
        FileOps *fileOps = nullptr;
        QQmlContext *context = nullptr;
    };
    // The window's own pane is the window itself (its item is the
    // QQuickWindow).
    struct Window {
        Pane main;
        QList<Pane> tabs;
    };
    Pane makePane(QQmlComponent &component, QQmlContext *parent, QObject *chooser = nullptr,
                  QQuickItem *parentItem = nullptr);
    void release(Pane &pane);
    void close(QObject *window);

    QQmlEngine *m_engine;
    Plugins *m_plugins;
    Places *m_places;
    QQmlComponent m_component;
    QQmlComponent m_tabComponent;
    // Most recently used first.
    QList<Window> m_windows;
    // Panes queued for deleteLater(), tracked so ~Windows() can destroy any
    // still alive before the QQmlEngine unwinds.
    QList<QPointer<QObject>> m_releasing;
};
