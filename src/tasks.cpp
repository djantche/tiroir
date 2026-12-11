#include "tasks.h"

#include "fileops.h"

#include <QQmlEngine>

Tasks *Tasks::instance() {
    static Tasks *shared = new Tasks;
    return shared;
}

void Tasks::registerQml() {
    qmlRegisterSingletonType<Tasks>("Tiroir", 1, 0, "Tasks", [](QQmlEngine *, QJSEngine *) -> QObject * {
        QQmlEngine::setObjectOwnership(instance(), QQmlEngine::CppOwnership);
        return instance();
    });
}

int Tasks::nextId() {
    static int last = 0;
    return ++last;
}

QVariantList Tasks::list() const {
    return FileOps::runningTasks() + FileOps::queuedTasks() + m_failed;
}

int Tasks::active() const {
    return int(FileOps::runningTasks().size() + FileOps::queuedTasks().size());
}

qreal Tasks::progress() const {
    const QVariantList running = FileOps::runningTasks();
    return running.isEmpty() ? -1 : running.first().toMap().value("progress").toReal();
}

void Tasks::addFailed(const QString &title, const QStringList &from, const QString &to, const QStringList &errors) {
    m_failed << QVariantMap{{"id", nextId()}, {"title", title},       {"state", "failed"}, {"status", errors.first()},
                            {"progress", -1}, {"from", from},         {"to", to},          {"errors", errors}};
    emit changed();
}

void Tasks::cancel(int id) {
    const auto failedAt = std::find_if(m_failed.begin(), m_failed.end(),
                                       [id](const QVariant &task) { return task.toMap().value("id").toInt() == id; });
    if (failedAt != m_failed.end()) {
        m_failed.erase(failedAt);
        emit changed();
        return;
    }
    FileOps::cancelTask(id);
}

void Tasks::forgetFailed() {
    m_failed.clear();
    emit changed();
}
