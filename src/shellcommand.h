#pragma once

#include <QObject>
#include <QStringList>
#include <QVariantList>

// yazi's command substitutions, for `shell` and the openers that run
// commands: in a command, %s is the selected files (or the one under the
// cursor, when nothing is selected), %h the one under the cursor, %d the
// folders of the selected files and %y the files that were yanked, each
// written for sh (quoted) and, when there are several, separated by a space.
// A digit after the letter takes one only (%s1 is the first selected file),
// a capital letter is the same for a file that isn't on this machine's disk
// (which is the same here), %% is a single %, and a leading t or T moves to
// the next or previous tab's own files (%ts).
class ShellCommand : public QObject {
    Q_OBJECT

public:
    static ShellCommand *instance();
    // Makes it the `ShellCommand` singleton of the `Tiroir` QML module.
    static void registerQml();

    // `run` with its % replaced, for `tabs`, each a map of `selected` (a list
    // of paths) and `hovered` (a path or nothing), `tab` being the one in use.
    Q_INVOKABLE static QString splat(const QString &run, const QVariantList &tabs, int tab,
                                     const QStringList &yanked = {});
    // Whether `run` takes every selected file at once (a %s or %d with no
    // number): one command for all of them, where otherwise there is one for
    // each file.
    Q_INVOKABLE static bool spread(const QString &run);
    // `text` as one word for sh.
    Q_INVOKABLE static QString quote(const QString &text);
};
