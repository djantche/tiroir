#include "shellcommand.h"

#include <QFileInfo>
#include <QQmlEngine>
#include <QVariantMap>

ShellCommand *ShellCommand::instance() {
    static ShellCommand *shared = new ShellCommand;
    return shared;
}

void ShellCommand::registerQml() {
    qmlRegisterSingletonType<ShellCommand>("Tiroir", 1, 0, "ShellCommand", [](QQmlEngine *, QJSEngine *) -> QObject * {
        QQmlEngine::setObjectOwnership(instance(), QQmlEngine::CppOwnership);
        return instance();
    });
}

QString ShellCommand::quote(const QString &text) {
    // Single quotes keep everything as it is, but for a single quote itself,
    // which closes them, is written escaped, and opens them again.
    QString quoted = text;
    quoted.replace('\'', QStringLiteral("'\\''"));
    return '\'' + quoted + '\'';
}

namespace {

// The digits after a letter, as the file wanted (counting from 1), or 0.
int takeNumber(const QString &run, qsizetype &at) {
    int number = 0;
    while (at < run.size() && run.at(at).isDigit())
        number = number * 10 + run.at(at++).digitValue();
    return number;
}

// `files` each for letter `kind` (s, h, y: the path; d: its folder), one if
// `number` says so, otherwise all, space between.
QString visit(const QStringList &files, QChar kind, int number) {
    const auto one = [kind](const QString &path) {
        const QString text = kind.toLower() == 'd' ? QFileInfo(path).absolutePath() : path;
        return ShellCommand::quote(text);
    };
    if (number > 0)
        return number <= files.size() ? one(files.at(number - 1)) : ShellCommand::quote({});
    QStringList words;
    for (const QString &path : files)
        words << one(path);
    return words.join(' ');
}

QStringList listOf(const QVariant &value) {
    return value.toStringList();
}

} // namespace

QString ShellCommand::splat(const QString &run, const QVariantList &tabs, int tab, const QStringList &yanked) {
    QString result;
    for (qsizetype i = 0; i < run.size(); ++i) {
        if (run.at(i) != '%' || i + 1 >= run.size()) {
            result += run.at(i);
            continue;
        }
        // A leading t or T moves to the next or previous tab.
        int at = tab;
        qsizetype j = i + 1;
        while (j < run.size() && (run.at(j) == 't' || run.at(j) == 'T'))
            at += run.at(j++) == 't' ? 1 : -1;
        const QChar kind = j < run.size() ? run.at(j) : QChar();
        const QVariantMap snap = at >= 0 && at < tabs.size() ? tabs.at(at).toMap() : QVariantMap();
        const QChar lower = kind.toLower();
        if (lower == 's' || lower == 'd') {
            qsizetype next = j + 1;
            const int number = takeNumber(run, next);
            result += visit(listOf(snap.value("selected")), kind, number);
            i = next - 1;
        } else if (lower == 'h') {
            const QString hovered = snap.value("hovered").toString();
            result += hovered.isEmpty() ? quote({}) : visit({hovered}, kind, 0);
            i = j;
        } else if (lower == 'y') {
            qsizetype next = j + 1;
            const int number = takeNumber(run, next);
            result += visit(yanked, kind, number);
            i = next - 1;
        } else if (j == i + 1 && kind == '%') {
            result += '%';
            i = j;
        } else {
            // Not one of ours: left as it was typed, % included.
            result += '%';
        }
    }
    return result;
}

bool ShellCommand::spread(const QString &run) {
    for (qsizetype i = 0; i + 1 < run.size(); ++i) {
        if (run.at(i) != '%')
            continue;
        qsizetype j = i + 1;
        while (j < run.size() && (run.at(j) == 't' || run.at(j) == 'T'))
            ++j;
        if (j < run.size() && QStringLiteral("sSdD").contains(run.at(j))) {
            qsizetype next = j + 1;
            if (takeNumber(run, next) == 0)
                return true;
        }
    }
    return false;
}
