#include "windows.h"

#include <QDir>
#include <QFileInfo>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickWindow>
#include <QUrl>
#include <utility>

#include "backend.h"
#include "fileops.h"
#include "foreignparent.h"

static void initQmlCache() {
    Q_INIT_RESOURCE(qmlcache_tiroir_core);
}

QString Windows::startPath(const QString &arg, QString *select) {
    if (arg.isEmpty())
        return QDir::homePath();
    const QUrl url(arg);
    const QString path = url.isLocalFile() ? url.toLocalFile() : QFileInfo(arg).absoluteFilePath();
    const QFileInfo info(path);
    if (info.isDir())
        return info.absoluteFilePath();
    if (info.exists() || info.isSymLink()) {
        if (select)
            *select = info.fileName();
        return info.absolutePath();
    }
    return QDir::homePath();
}

Windows::Windows(QQmlEngine *engine, Plugins *plugins, Places *places, QObject *parent)
    : QObject(parent), m_engine(engine), m_plugins(plugins), m_places(places),
      m_component((initQmlCache(), engine), QUrl("qrc:/TiroirUI/Main.qml")),
      m_tabComponent(engine, QUrl("qrc:/TiroirUI/FolderPane.qml")) {
    // Only a file chooser's windows have one.
    engine->rootContext()->setContextProperty("chooser", static_cast<QObject *>(nullptr));
    // For the window to open and close its tabs.
    engine->rootContext()->setContextProperty("windows", this);
}

Windows::~Windows() {
    // Destroy panes queued via deleteLater() and any still-open windows while
    // their contexts, backends, and the QQmlEngine are still alive.
    const QList<QPointer<QObject>> releasing = std::exchange(m_releasing, {});
    for (const QPointer<QObject> &item : releasing) {
        if (item) {
            item->disconnect(this);
            delete item.data();
        }
    }
    const QList<Window> open = std::exchange(m_windows, {});
    for (const Window &w : open) {
        for (const Pane &tab : w.tabs)
            delete tab.item.data();
        if (w.main.item)
            w.main.item->disconnect(this);
        delete w.main.item.data();
    }
}

Windows::Pane Windows::makePane(QQmlComponent &component, QQmlContext *parent, QObject *chooser,
                                QQuickItem *parentItem) {
    // A context per pane overrides `backend` and `fileOps`; everything else
    // comes from the contexts above it, shared.
    Pane pane;
    pane.context = new QQmlContext(parent, this);
    pane.backend = new Backend({}, this);
    pane.backend->setPlugins(m_plugins);
    if (m_places)
        pane.backend->setPlaces(m_places);
    pane.fileOps = new FileOps(this);
    pane.backend->setFileOps(pane.fileOps);
    pane.context->setContextProperty("backend", pane.backend);
    pane.context->setContextProperty("fileOps", pane.fileOps);
    if (chooser) {
        pane.context->setContextProperty("chooser", chooser);
        pane.backend->setChoosing(true);
    }
    // A tab is put in its window before it completes, so that it knows the
    // window from the start.
    pane.item = component.beginCreate(pane.context);
    if (auto *item = qobject_cast<QQuickItem *>(pane.item.data()); item && parentItem) {
        item->setParent(parentItem);
        item->setParentItem(parentItem);
        QQmlEngine::setObjectOwnership(item, QQmlEngine::CppOwnership);
    }
    if (pane.item)
        component.completeCreate();
    if (!pane.item) {
        qWarning().noquote() << component.errorString();
        release(pane);
        return {};
    }
    connect(pane.backend, &Backend::newWindowRequested, this, [this](const QString &path) { open(path); });
    return pane;
}

Backend *Windows::open(const QString &folder, const QString &select, QObject *chooser, const QString &parentWindow) {
    Pane main = makePane(m_component, m_engine->rootContext(), chooser);
    auto *window = qobject_cast<QQuickWindow *>(main.item);
    if (!window) {
        release(main);
        return nullptr;
    }
    if (!parentWindow.isEmpty())
        ForeignParent::attach(window, parentWindow);
    m_windows.prepend(Window{main, {}});
    connect(window, &QQuickWindow::closing, this, [this, window] { close(window); });

    if (select.isEmpty()) {
        main.backend->navigate(folder);
    } else {
        if (select.startsWith('.'))
            main.backend->folder()->setShowHidden(true);
        main.backend->showItem(folder + "/" + select);
    }
    return main.backend;
}

QQuickItem *Windows::newTab(QQuickWindow *window, QQuickItem *parent) {
    for (Window &w : m_windows) {
        if (w.main.item != window)
            continue;
        Pane tab = makePane(m_tabComponent, m_engine->rootContext(), nullptr, parent);
        auto *item = qobject_cast<QQuickItem *>(tab.item.data());
        if (!item) {
            release(tab);
            return nullptr;
        }
        w.tabs.append(tab);
        return item;
    }
    return nullptr;
}

void Windows::closeTab(QQuickWindow *window, QQuickItem *tab) {
    for (Window &w : m_windows) {
        if (w.main.item != window)
            continue;
        for (int i = 0; i < w.tabs.size(); ++i) {
            if (w.tabs[i].item != tab)
                continue;
            Pane closed = w.tabs.takeAt(i);
            release(closed);
            return;
        }
    }
}

Backend *Windows::latest() const {
    return m_windows.isEmpty() ? nullptr : m_windows.first().main.backend;
}

void Windows::close(QObject *window) {
    for (int i = 0; i < m_windows.size(); ++i) {
        if (m_windows[i].main.item != window)
            continue;
        Window w = m_windows.takeAt(i);
        // Releasing a backend also closes its preview, if one is open.
        for (Pane &tab : w.tabs)
            release(tab);
        release(w.main);
        return;
    }
}

void Windows::release(Pane &pane) {
    // The pane goes first, then what its QML was bound to. Its file work
    // goes once it's done, so what that changes can still be undone.
    if (pane.item) {
        m_releasing.removeIf([](const QPointer<QObject> &p) { return p.isNull(); });
        m_releasing.append(pane.item);
        pane.item->deleteLater();
    }
    if (pane.backend)
        pane.backend->deleteLater();
    if (pane.fileOps)
        pane.fileOps->deleteWhenDone();
    if (pane.context)
        pane.context->deleteLater();
    pane = {};
}
