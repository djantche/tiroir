#include "jumper.h"

#include <QDir>
#include <QFileInfo>
#include <QQmlEngine>
#include <QStandardPaths>

Jumper::Jumper(QObject *parent) : QObject(parent) {
    // Read as it arrives: a big home lists for a while, and what's in can
    // be picked from already.
    connect(&m_process, &QProcess::readyReadStandardOutput, this, [this] {
        m_pending += m_process.readAllStandardOutput();
        const qsizetype end = m_pending.lastIndexOf('\n');
        if (end < 0)
            return;
        const QString root = m_kind == "files" ? (m_folder.endsWith('/') ? m_folder : m_folder + '/') : QString();
        for (const QByteArray &line : m_pending.left(end).split('\n'))
            if (!line.isEmpty())
                m_all << root + QFile::decodeName(line);
        m_pending.remove(0, end + 1);
        emit listChanged();
    });
    connect(&m_process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus) {
        if (code != 0 && m_all.isEmpty() && m_error.isEmpty())
            m_error = QString::fromLocal8Bit(m_process.readAllStandardError()).trimmed();
        emit listChanged();
    });
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError) { emit listChanged(); });
}

Jumper *Jumper::instance() {
    static Jumper *shared = new Jumper;
    return shared;
}

void Jumper::registerQml() {
    qmlRegisterSingletonType<Jumper>("Tiroir", 1, 0, "Jumper", [](QQmlEngine *, QJSEngine *) -> QObject * {
        QQmlEngine::setObjectOwnership(instance(), QQmlEngine::CppOwnership);
        return instance();
    });
}

void Jumper::list(const QString &kind, const QString &folder) {
    if (m_process.state() != QProcess::NotRunning) {
        m_process.kill();
        m_process.waitForFinished();
    }
    m_kind = kind;
    m_folder = folder;
    m_error.clear();
    m_all.clear();
    m_pending.clear();
    const bool files = kind == "files";
    const QString tool = files ? fd : zoxide;
    if (QStandardPaths::findExecutable(tool).isEmpty()) {
        m_error = files ? tr("Jumping to a file needs fd: install the fd package.")
                        : tr("Jumping to a folder needs zoxide: install the zoxide package.");
        emit listChanged();
        return;
    }
    if (files) {
        m_process.setWorkingDirectory(folder);
        m_process.start(tool, {"--type", "f", "--type", "d", "--max-results", "50000", "--color", "never"});
    } else {
        m_process.setWorkingDirectory(QDir::homePath());
        m_process.start(tool, {"query", "--list"});
    }
    emit listChanged();
}

int Jumper::score(const QString &text, const QString &query, bool caseSensitive) {
    if (query.isEmpty())
        return 0;
    const Qt::CaseSensitivity cs = caseSensitive ? Qt::CaseSensitive : Qt::CaseInsensitive;
    // Each letter in order; letters that follow one another, and those at
    // the start of a word or of the name, count for more. Spaces separate
    // words that may come in any order.
    int total = 0;
    const qsizetype nameStart = text.lastIndexOf('/', text.size() - 2) + 1;
    for (const QString &word : query.split(' ', Qt::SkipEmptyParts)) {
        qsizetype at = -1, previous = -2;
        int points = 0;
        for (const QChar c : word) {
            at = text.indexOf(c, at + 1, cs);
            if (at < 0)
                return -1;
            points += 1;
            if (at == previous + 1)
                points += 4;
            if (at == 0 || !text.at(at - 1).isLetterOrNumber())
                points += 3;
            if (at >= nameStart)
                points += 2;
            previous = at;
        }
        total += points;
    }
    // Shorter paths, for the same letters, are closer.
    return total * 1000 - int(qMin<qsizetype>(999, text.size()));
}

QVariantList Jumper::matches(const QString &query, int limit) const {
    const QString q = query.trimmed();
    const bool caseSensitive = q != q.toLower();
    QList<std::pair<int, qsizetype>> scored;
    for (qsizetype i = 0; i < m_all.size(); ++i) {
        // Nothing typed keeps zoxide's order and fd's, best and nearest first.
        const int s = q.isEmpty() ? -int(i) : score(m_all.at(i), q, caseSensitive);
        if (s >= 0 || q.isEmpty())
            scored << std::pair{s, i};
    }
    std::stable_sort(scored.begin(), scored.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    QVariantList out;
    const QString home = QDir::homePath();
    for (const auto &[s, i] : scored) {
        if (out.size() >= limit)
            break;
        const QString path = QDir::cleanPath(m_all.at(i));
        const QFileInfo info(path);
        // Where it is: below the folder z looks in, from that folder (its
        // own items say nothing); a remembered folder, from home.
        QString where = path == "/" ? QString() : info.path();
        const QString folder = QDir::cleanPath(m_folder);
        if (m_kind == "files" && where == folder)
            where.clear();
        else if (m_kind == "files" && where.startsWith(folder + '/'))
            where = where.mid(folder.size() + 1);
        else if (where == home || where.startsWith(home + '/'))
            where = "~" + where.mid(home.size());
        const QString name = path == "/" ? path : info.fileName();
        out << QVariantMap{{"path", path}, {"name", name}, {"where", where}, {"isDir", info.isDir()}};
    }
    return out;
}

void Jumper::learn(const QString &folder) {
    if (!folder.startsWith('/') || QStandardPaths::findExecutable(zoxide).isEmpty())
        return;
    QProcess::startDetached(zoxide, {"add", "--", folder});
}
