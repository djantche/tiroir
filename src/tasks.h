#pragma once

#include <QObject>
#include <QStringList>
#include <QVariantList>

// yazi's task manager (w): every piece of file work, in whichever pane it was
// asked for. What runs and what waits stays with each FileOps, which does the
// work; this lists it all, and keeps what failed until the user lets go of it,
// as yazi does. A task that succeeds or is cancelled just leaves the list.
class Tasks : public QObject {
    Q_OBJECT
    // {id, title, state ("running", "queued" or "failed"), status, progress
    // (0..1, or -1 when unknown), from, to, errors}, in that order of states.
    Q_PROPERTY(QVariantList list READ list NOTIFY changed)
    // How many run or wait, and how many failed.
    Q_PROPERTY(int active READ active NOTIFY changed)
    Q_PROPERTY(int failed READ failed NOTIFY changed)
    // How far the first running task has got, or -1.
    Q_PROPERTY(qreal progress READ progress NOTIFY changed)

public:
    static Tasks *instance();
    // Makes it the `Tasks` singleton of the `Tiroir` QML module.
    static void registerQml();

    QVariantList list() const;
    int active() const;
    int failed() const { return int(m_failed.size()); }
    qreal progress() const;

    // An id no other task has had.
    static int nextId();
    void addFailed(const QString &title, const QStringList &from, const QString &to, const QStringList &errors);
    // Stops a running task at the next file, takes a waiting one out of the
    // queue, or forgets a failed one (yazi's x).
    Q_INVOKABLE void cancel(int id);
    // Something about the running or waiting tasks changed.
    void refresh() { emit changed(); }
    // Forgets the failed ones, for tests.
    void forgetFailed();

signals:
    void changed();

private:
    explicit Tasks(QObject *parent = nullptr) : QObject(parent) {}

    QVariantList m_failed;
};
