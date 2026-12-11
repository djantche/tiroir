#pragma once

#include <QObject>
#include <QProcess>
#include <QStringList>
#include <QVariantList>

// What yazi's z and Z jump among: everything under a folder (fd lists it,
// as yazi's fzf plugin is given it) or the folders zoxide remembers, best
// first. Tiroir filters them itself as they're typed, in its own picker,
// rather than running fzf in a terminal. Each folder shown is told to
// zoxide, so it learns where the user goes.
class Jumper : public QObject {
    Q_OBJECT
    // "files" (z) or "folders" (Z), and the folder `files` lists under.
    Q_PROPERTY(QString kind READ kind NOTIFY listChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY listChanged)
    // What went wrong (a missing tool, said with its package), or empty.
    Q_PROPERTY(QString error READ error NOTIFY listChanged)
    Q_PROPERTY(int total READ total NOTIFY listChanged)

public:
    explicit Jumper(QObject *parent = nullptr);
    static Jumper *instance();
    // Makes it the `Jumper` singleton of the `Tiroir` QML module.
    static void registerQml();

    QString kind() const { return m_kind; }
    bool loading() const { return m_process.state() != QProcess::NotRunning; }
    QString error() const { return m_error; }
    int total() const { return int(m_all.size()); }

    // Starts listing what z (`files`, under `folder`) or Z (`folders`) jumps among.
    Q_INVOKABLE void list(const QString &kind, const QString &folder);
    // The best matches for `query` (at most `limit`), as {path, name, where,
    // isDir}: each letter of it in order, ignoring case unless it has a
    // capital, the closest together and nearest the name's start first.
    Q_INVOKABLE QVariantList matches(const QString &query, int limit = 200) const;
    // Tells zoxide a folder was visited, when zoxide is there.
    Q_INVOKABLE static void learn(const QString &folder);

    // How well `query` matches `text`: -1 for not at all, more for better.
    static int score(const QString &text, const QString &query, bool caseSensitive);

    // The tools, by name, for tests to point at others.
    static inline QString fd = QStringLiteral("fd");
    static inline QString zoxide = QStringLiteral("zoxide");

signals:
    void listChanged();

private:
    QProcess m_process;
    QString m_kind, m_folder, m_error;
    QStringList m_all;
    QByteArray m_pending;
};
