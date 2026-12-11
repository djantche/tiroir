#include "test_helpers.h"
#include "jumper.h"
#include "shellcommand.h"
#include <QScopeGuard>
#include <QProcess>

#include <QClipboard>
#include <QSignalSpy>

// yazi's keymap and the engine that runs it: the notation, the preset and a
// user's keymap.toml read over it, chords and which-key, and the keys
// driving the real window.
class KeysTests : public TiroirTestBase {
    Q_OBJECT

private:
    static QStringList names(const QVariantList &commands)
    {
        QStringList out;
        for (const QVariant &c : commands)
            out << c.toMap().value("run").toString();
        return out;
    }

private slots:
    void keyNotationIsYazis()
    {
        QCOMPARE(KeyMap::normalizeKey("j"), QString("j"));
        QCOMPARE(KeyMap::normalizeKey("G"), QString("G"));
        QCOMPARE(KeyMap::normalizeKey("~"), QString("~"));
        QCOMPARE(KeyMap::normalizeKey("<Space>"), QString("<Space>"));
        QCOMPARE(KeyMap::normalizeKey("<space>"), QString("<Space>"));
        QCOMPARE(KeyMap::normalizeKey("<S-Space>"), QString("<S-Space>"));
        QCOMPARE(KeyMap::normalizeKey("<c-a>"), QString("<C-a>"));
        QCOMPARE(KeyMap::normalizeKey("<C-S-a>"), QString("<C-A>"));
        QCOMPARE(KeyMap::normalizeKey("<C-A>"), QString("<C-A>"));
        QCOMPARE(KeyMap::normalizeKey("<S-a>"), QString("A"));
        QCOMPARE(KeyMap::normalizeKey("<C-->"), QString("<C-->"));
        QCOMPARE(KeyMap::normalizeKey("<C-[>"), QString("<C-[>"));
        QCOMPARE(KeyMap::normalizeKey("<S-Enter>"), QString("<S-Enter>"));
        QCOMPARE(KeyMap::normalizeKey("<esc>"), QString("<Esc>"));
        QCOMPARE(KeyMap::normalizeKey("<F12>"), QString("<F12>"));
        QCOMPARE(KeyMap::normalizeKey("<A-PageUp>"), QString("<A-PageUp>"));
        QCOMPARE(KeyMap::normalizeKey("<Nope-x>"), QString());
        QCOMPARE(KeyMap::normalizeKey(""), QString());
    }

    void keyPressesNameTheirKey()
    {
        QCOMPARE(KeyMap::keyName(Qt::Key_J, Qt::NoModifier, "j"), QString("j"));
        QCOMPARE(KeyMap::keyName(Qt::Key_G, Qt::ShiftModifier, "G"), QString("G"));
        QCOMPARE(KeyMap::keyName(Qt::Key_AsciiTilde, Qt::ShiftModifier, "~"), QString("~"));
        QCOMPARE(KeyMap::keyName(Qt::Key_Question, Qt::ShiftModifier, "?"), QString("?"));
        QCOMPARE(KeyMap::keyName(Qt::Key_D, Qt::ControlModifier, "\x04"), QString("<C-d>"));
        QCOMPARE(KeyMap::keyName(Qt::Key_A, Qt::ControlModifier | Qt::ShiftModifier, "\x01"), QString("<C-A>"));
        QCOMPARE(KeyMap::keyName(Qt::Key_Minus, Qt::ControlModifier, ""), QString("<C-->"));
        QCOMPARE(KeyMap::keyName(Qt::Key_Space, Qt::NoModifier, " "), QString("<Space>"));
        QCOMPARE(KeyMap::keyName(Qt::Key_Return, Qt::ShiftModifier, "\r"), QString("<S-Enter>"));
        QCOMPARE(KeyMap::keyName(Qt::Key_Escape, Qt::NoModifier, "\x1b"), QString("<Esc>"));
        QCOMPARE(KeyMap::keyName(Qt::Key_Backtab, Qt::ShiftModifier, ""), QString("<S-Tab>"));
        QCOMPARE(KeyMap::keyName(Qt::Key_F1, Qt::NoModifier, ""), QString("<F1>"));
        QCOMPARE(KeyMap::keyName(Qt::Key_B, Qt::AltModifier, ""), QString("<A-b>"));
        QCOMPARE(KeyMap::keyName(Qt::Key_Shift, Qt::ShiftModifier, ""), QString());
    }

    void commandsAreTakenApart()
    {
        QVariantMap c = KeyMap::parseCommand("sort mtime --reverse=yes", "mgr");
        QCOMPARE(c.value("name").toString(), QString("sort"));
        QCOMPARE(c.value("layer").toString(), QString("mgr"));
        QCOMPARE(c.value("args").toStringList(), QStringList{"mtime"});
        QCOMPARE(c.value("opts").toMap().value("reverse").toString(), QString("yes"));

        c = KeyMap::parseCommand("arrow -50%", "mgr");
        QCOMPARE(c.value("args").toStringList(), QStringList{"-50%"});

        c = KeyMap::parseCommand("shell --block --interactive", "mgr");
        QVERIFY(c.value("opts").toMap().value("block").toBool());
        QVERIFY(c.value("opts").toMap().value("interactive").toBool());

        c = KeyMap::parseCommand("tasks:show", "mgr");
        QCOMPARE(c.value("layer").toString(), QString("tasks"));
        QCOMPARE(c.value("name").toString(), QString("show"));

        c = KeyMap::parseCommand("cd '~/My Files'", "mgr");
        QCOMPARE(c.value("args").toStringList(), QStringList{"~/My Files"});
    }

    void presetIsYazis()
    {
        QTemporaryDir dir;
        KeyMap keymap(dir.path());
        QVERIFY2(keymap.error().isEmpty(), qPrintable(keymap.error()));
        const QList<Chord> mgr = keymap.chords("mgr");
        QVERIFY(mgr.size() > 100);
        const auto find = [&](const QStringList &on) {
            for (const Chord &c : mgr)
                if (c.on == on)
                    return c.run;
            return QStringList();
        };
        QCOMPARE(find({"j"}), QStringList{"arrow next"});
        QCOMPARE(find({"g", "g"}), QStringList{"arrow top"});
        QCOMPARE(find({"<C-a>"}), QStringList{"toggle_all --state=on"});
        QCOMPARE(find({"<Space>"}), (QStringList{"toggle", "arrow 1"}));
        // Tiroir's own keys over yazi's: the clipboard's, not close.
        QCOMPARE(find({"<C-c>"}), QStringList{"yank"});
        QCOMPARE(find({"<C-x>"}), QStringList{"yank --cut"});
        QCOMPARE(find({"<C-v>"}), QStringList{"paste"});
        int closes = 0;
        for (const Chord &c : mgr)
            closes += c.on == QStringList{"<C-c>"};
        QCOMPARE(closes, 1);
        QVERIFY(!keymap.chords("tasks").isEmpty());
        QVERIFY(!keymap.chords("input").isEmpty());
    }

    void userKeymapIsReadOverThePresetAndFollowed()
    {
        QTemporaryDir dir;
        write(dir.filePath("keymap.toml"), R"(
[mgr]
prepend_keymap = [
    { on = "j", run = "arrow 2", desc = "Two down" },
    { on = [ "g", "w" ], run = "cd ~/Work" },
]
append_keymap = [
    { on = "k", run = "arrow -5" },
    { on = "<C-y>", run = "plugin custom" },
]
)");
        KeyMap keymap(dir.path());
        QVERIFY2(keymap.error().isEmpty(), qPrintable(keymap.error()));
        const QList<Chord> mgr = keymap.chords("mgr");
        // Prepended first, and the preset's own `j` dropped for it.
        QCOMPARE(mgr.first().on, QStringList{"j"});
        QCOMPARE(mgr.first().run, QStringList{"arrow 2"});
        int js = 0, ks = 0;
        bool appended = false;
        for (const Chord &c : mgr) {
            js += c.on == QStringList{"j"};
            if (c.on == QStringList{"k"}) {
                ++ks;
                QCOMPARE(c.run, QStringList{"arrow prev"});
            }
            appended = appended || c.on == QStringList{"<C-y>"};
        }
        QCOMPARE(js, 1);
        // An appended chord the preset has already is dropped.
        QCOMPARE(ks, 1);
        QVERIFY(appended);
        QCOMPARE(mgr.last().on, QStringList{"<C-y>"});

        // Saved again (as an editor does, replacing the file), it's read again.
        QSignalSpy changed(&keymap, &KeyMap::changed);
        write(dir.filePath("keymap.toml.new"), R"(
[mgr]
keymap = [ { on = "x", run = "quit" } ]
)");
        QVERIFY(QFile::remove(dir.filePath("keymap.toml")));
        QVERIFY(QFile::rename(dir.filePath("keymap.toml.new"), dir.filePath("keymap.toml")));
        QTRY_VERIFY(!changed.isEmpty());
        QTRY_COMPARE(keymap.chords("mgr").size(), 1);
        QCOMPARE(keymap.chords("mgr").first().run, QStringList{"quit"});
        // Other layers keep the preset's.
        QVERIFY(keymap.chords("tasks").size() > 1);
    }

    void aBrokenKeymapSaysWhyAndKeepsThePreset()
    {
        QTemporaryDir dir;
        write(dir.filePath("keymap.toml"), "[mgr]\nprepend_keymap = [ { on = \"<Bogus-x>\", run = \"quit\" } ]\n");
        KeyMap keymap(dir.path());
        QVERIFY(keymap.error().contains("unknown key"));
        QVERIFY(keymap.error().contains("keymap.toml:2"));
        QVERIFY(keymap.chords("mgr").size() > 100);

        write(dir.filePath("keymap.toml"), "[mgr\n");
        QTRY_VERIFY(keymap.error().contains("keymap.toml:1"));
        QVERIFY(keymap.chords("mgr").size() > 100);

        QVERIFY(QFile::remove(dir.filePath("keymap.toml")));
        QTRY_VERIFY(keymap.error().isEmpty());
    }

    void engineRunsChordsAndWaitsOnLongerOnes()
    {
        QTemporaryDir dir;
        KeyMap keymap(dir.path());
        KeyEngine engine;
        engine.setKeyMap(&keymap);
        QSignalSpy triggered(&engine, &KeyEngine::triggered);

        // One key, one chord.
        QVERIFY(engine.press("j"));
        QCOMPARE(names(triggered.takeFirst().first().toList()), QStringList{"arrow next"});
        QVERIFY(engine.press("<Space>"));
        QCOMPARE(names(triggered.takeFirst().first().toList()), (QStringList{"toggle", "arrow 1"}));

        // g waits, listing what can follow, and the next key finishes it.
        QVERIFY(engine.press("g"));
        QVERIFY(triggered.isEmpty());
        QCOMPARE(engine.pending(), QString("g"));
        QStringList next;
        for (const QVariant &c : engine.candidates())
            next << c.toMap().value("keys").toString();
        QVERIFY(next.contains("g") && next.contains("h") && next.contains("<Space>"));
        QVERIFY(engine.wants("q"));
        QVERIFY(engine.press("h"));
        QCOMPARE(names(triggered.takeFirst().first().toList()), QStringList{"cd ~"});
        QCOMPARE(engine.pending(), QString());

        // A key no chord goes on with lets go of it, running nothing.
        QVERIFY(engine.press("g"));
        QVERIFY(engine.press("x"));
        QVERIFY(triggered.isEmpty());
        QCOMPARE(engine.pending(), QString());
        QVERIFY(engine.candidates().isEmpty());

        // Keys no chord starts aren't taken; nor are those passed through.
        QVERIFY(!engine.wants("<C-F12>"));
        QVERIFY(engine.wants("<Up>"));
        engine.setPassThrough({"<Up>"});
        QVERIFY(!engine.wants("<Up>"));
        QVERIFY(!engine.press("<Up>"));

        // Disabled, it takes nothing, and drops a chord under way.
        QVERIFY(engine.press("g"));
        engine.setEnabled(false);
        QCOMPARE(engine.pending(), QString());
        QVERIFY(!engine.press("j"));
        QVERIFY(triggered.isEmpty());
    }

    void yazisKeysDriveTheWindow()
    {
        QTemporaryDir dir;
        // Folders mixed in, as Folio sorts by default: the folder comes last.
        for (const char *name : {"a.txt", "b.txt", "c.txt", "d.txt"})
            write(dir.filePath(name), "x");
        QVERIFY(QDir(dir.path()).mkpath("sub"));
        write(dir.filePath("sub/inner.txt"), "x");
        write(dir.filePath(".hidden"), "x");

        TiroirWindowFixture f(dir.path(), dir.path(), QStringLiteral("list"), QSize(1100, 640), 5);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        FolderModel *m = f.backend->folder();
        const auto cursor = [&] { return f.pane->property("currentIndex").toInt(); };
        const auto cursorName = [&] { return m->get(cursor()).value("name").toString(); };
        QTRY_COMPARE(cursor(), 0);
        QCOMPARE(cursorName(), QString("a.txt"));

        // j and k move, and wrap around the ends.
        typeText(f.window, "jj");
        QTRY_COMPARE(cursor(), 2);
        typeText(f.window, "k");
        QTRY_COMPARE(cursor(), 1);
        typeText(f.window, "kk");
        QTRY_COMPARE(cursor(), 4);
        // gg and G go to the ends, gg through the which-key popup.
        typeText(f.window, "g");
        QQuickItem *which = findVisibleItem(f.window->contentItem(), [](QQuickItem *item) {
            return item->objectName() == "whichKey";
        });
        QVERIFY(which);
        QTRY_VERIFY(which->isVisible());
        typeText(f.window, "g");
        QTRY_COMPARE(cursor(), 0);
        QTRY_VERIFY(!which->isVisible());
        typeText(f.window, "G");
        QTRY_COMPARE(cursor(), 4);

        // Space marks the cursor's item and steps on; moving keeps the marks.
        typeText(f.window, "gg");
        QTRY_COMPARE(cursor(), 0);
        typeText(f.window, "j");
        QTRY_COMPARE(cursor(), 1);
        QTest::keyClick(f.window, Qt::Key_Space);
        QTRY_COMPARE(cursor(), 2);
        QTest::keyClick(f.window, Qt::Key_Space);
        QTRY_COMPARE(m->selectedCount(), 2);
        typeText(f.window, "j");
        QTRY_COMPARE(cursor(), 4);
        QCOMPARE(m->selectedPaths(), (QStringList{dir.filePath("b.txt"), dir.filePath("c.txt")}));
        // Ctrl+R inverts, Ctrl+A selects all, Escape lets go of a selection of several.
        QTest::keyClick(f.window, Qt::Key_R, Qt::ControlModifier);
        QTRY_COMPARE(m->selectedPaths(), (QStringList{dir.filePath("a.txt"), dir.filePath("d.txt"), dir.filePath("sub")}));
        QTest::keyClick(f.window, Qt::Key_A, Qt::ControlModifier);
        QTRY_COMPARE(m->selectedCount(), 5);
        QTest::keyClick(f.window, Qt::Key_Escape);
        QTRY_COMPARE(m->selectedCount(), 1);

        // . shows hidden files and hides them again.
        typeText(f.window, ".");
        QTRY_COMPARE(m->count(), 6);
        typeText(f.window, ".");
        QTRY_COMPARE(m->count(), 5);

        // o goes into the folder under the cursor, h back out to it, H and L
        // through history.
        typeText(f.window, "G");
        QTRY_COMPARE(cursorName(), QString("sub"));
        typeText(f.window, "o");
        QTRY_COMPARE(f.backend->path(), dir.filePath("sub"));
        typeText(f.window, "h");
        QTRY_COMPARE(f.backend->path(), dir.path());
        QTRY_COMPARE(cursorName(), QString("sub"));
        typeText(f.window, "H");
        QTRY_COMPARE(f.backend->path(), dir.filePath("sub"));
        typeText(f.window, "L");
        QTRY_COMPARE(f.backend->path(), dir.path());

        // f opens the filter.
        QTRY_VERIFY(f.pane->property("keys").toBool());
        typeText(f.window, "fc");
        QTRY_COMPARE(m->narrow(), QString("c"));
        QTest::keyClick(f.window, Qt::Key_Escape);
        QTRY_COMPARE(m->narrow(), QString());
        QTRY_VERIFY(f.pane->property("keys").toBool());

        // What Tiroir doesn't do yet is said, not ignored.
        auto *said = f.pane->findChild<QQuickItem *>(QStringLiteral("sortSaid"));
        QVERIFY(said);
        typeText(f.window, "J");
        QTRY_VERIFY(said->isVisible());
        QVERIFY(said->property("text").toString().contains("seek"));

        // ~ opens the help, and while it's up the keys are its own.
        const int before = cursor();
        typeText(f.window, "~");
        QTRY_VERIFY(f.window->property("helpVisible").toBool());
        typeText(f.window, "j");
        QCOMPARE(cursor(), before);
        QTest::keyClick(f.window, Qt::Key_Escape);
        QTRY_VERIFY(!f.window->property("helpVisible").toBool());
    }

    void clipboardKeysCopyCutAndPasteFiles()
    {
        QTemporaryDir dir;
        write(dir.filePath("a.txt"), "a");
        write(dir.filePath("b.txt"), "b");
        QVERIFY(QDir(dir.path()).mkpath("sub"));

        TiroirWindowFixture f(dir.path(), dir.path(), QStringLiteral("list"), QSize(1100, 640), 3);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        FolderModel *m = f.backend->folder();
        const auto cursorName = [&] { return m->get(f.pane->property("currentIndex").toInt()).value("name").toString(); };

        // Ctrl+C copies the file under the cursor, and leaves the window open.
        typeText(f.window, "gg");
        QTRY_COMPARE(cursorName(), QString("a.txt"));
        QTest::keyClick(f.window, Qt::Key_C, Qt::ControlModifier);
        typeText(f.window, "j");
        QTRY_COMPARE(cursorName(), QString("b.txt"));
        // Ctrl+X cuts the next, which then moves rather than copies.
        QTest::keyClick(f.window, Qt::Key_X, Qt::ControlModifier);
        typeText(f.window, "G");
        QTRY_COMPARE(cursorName(), QString("sub"));
        typeText(f.window, "o");
        QTRY_COMPARE(f.backend->path(), dir.filePath("sub"));
        QTest::keyClick(f.window, Qt::Key_V, Qt::ControlModifier);
        QTRY_VERIFY(QFile::exists(dir.filePath("sub/b.txt")));
        QTRY_VERIFY(!QFile::exists(dir.filePath("b.txt")));
        QVERIFY(QFile::exists(dir.filePath("a.txt")));
        QVERIFY(!QFile::exists(dir.filePath("sub/a.txt")));
        QVERIFY(f.window->isVisible());
    }

    void taskManagerKeepsWhatFailedUntilItsLetGoOf()
    {
        QTemporaryDir dir;
        write(dir.filePath("a.txt"), "a");
        Tasks::instance()->forgetFailed();

        TiroirWindowFixture f(dir.path(), dir.path(), QStringLiteral("list"), QSize(1100, 640), 1);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());

        // A link where the name is taken can't be made.
        typeText(f.window, "y-");
        QTRY_COMPARE(Tasks::instance()->failed(), 1);
        auto *failed = f.pane->findChild<QQuickItem *>(QStringLiteral("statusFailed"));
        QVERIFY(failed);
        QTRY_VERIFY(failed->isVisible());

        const auto shown = [&](const char *name) {
            return findVisibleItem(f.window->contentItem(), [&](QQuickItem *item) { return item->objectName() == name; });
        };
        const auto textOf = [&](const char *name) {
            QQuickItem *item = shown(name);
            return item ? item->property("text").toString() : QString();
        };

        // w opens the task manager, which has the keyboard.
        typeText(f.window, "w");
        QTRY_VERIFY(f.window->property("tasksVisible").toBool());
        QTRY_VERIFY(textOf("taskTitle").startsWith("Link 1 item"));
        QVERIFY(!f.pane->property("keys").toBool());

        // Enter shows it in full; Escape folds it back, then closes.
        QTest::keyClick(f.window, Qt::Key_Return);
        QTRY_VERIFY(textOf("taskErrors").contains("a.txt is already there"));
        QTest::keyClick(f.window, Qt::Key_Escape);
        QTRY_VERIFY(!shown("taskErrors"));
        QVERIFY(f.window->property("tasksVisible").toBool());
        QTest::keyClick(f.window, Qt::Key_Escape);
        QTRY_VERIFY(!f.window->property("tasksVisible").toBool());
        QTRY_VERIFY(f.pane->property("keys").toBool());

        // The help over it gives it the keyboard back.
        typeText(f.window, "w~");
        QTRY_VERIFY(f.window->property("helpVisible").toBool());
        QTest::keyClick(f.window, Qt::Key_Escape);
        QTRY_VERIFY(!f.window->property("helpVisible").toBool());
        QVERIFY(f.window->property("tasksVisible").toBool());

        // x lets go of it, and w closes.
        QTRY_VERIFY(shown("taskRow"));
        typeText(f.window, "x");
        QTRY_COMPARE(Tasks::instance()->failed(), 0);
        QTRY_VERIFY(shown("noTasks"));
        typeText(f.window, "w");
        QTRY_VERIFY(!f.window->property("tasksVisible").toBool());
        QTRY_VERIFY(f.pane->property("keys").toBool());
    }

    void listOpensFoldersInPlace()
    {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath("sub/inner"));
        write(dir.filePath("sub/z.txt"), "z");
        write(dir.filePath("top.txt"), "t");
        QVERIFY(QDir(dir.path()).mkpath("root"));

        TiroirWindowFixture f(dir.path(), dir.filePath("root"), QStringLiteral("list"), QSize(1100, 640), 0);
        QVERIFY(f.ready);
        f.backend->navigate(dir.path());
        QTRY_COMPARE(f.backend->folder()->count(), 3);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        FolderModel *m = f.backend->folder();
        const auto cursorName = [&] { return m->get(f.pane->property("currentIndex").toInt()).value("name").toString(); };

        // l opens the folder in place, then steps into it; h steps back
        // out, closes it, then goes up a folder.
        typeText(f.window, "gg");
        QTRY_COMPARE(cursorName(), QString("root"));
        typeText(f.window, "j");
        QTRY_COMPARE(cursorName(), QString("sub"));
        typeText(f.window, "l");
        QTRY_COMPARE(m->count(), 5);
        QCOMPARE(f.backend->path(), dir.path());
        typeText(f.window, "l");
        QTRY_COMPARE(cursorName(), QString("inner"));
        typeText(f.window, "h");
        QTRY_COMPARE(cursorName(), QString("sub"));
        typeText(f.window, "h");
        QTRY_COMPARE(m->count(), 3);
        // o goes into it.
        typeText(f.window, "o");
        QTRY_COMPARE(f.backend->path(), dir.filePath("sub"));
        typeText(f.window, "h");
        QTRY_COMPARE(f.backend->path(), dir.path());
    }

    void gridMovesInFourDirections()
    {
        QTemporaryDir dir;
        for (int i = 0; i < 12; ++i)
            QVERIFY(QDir(dir.path()).mkpath(QStringLiteral("d%1").arg(i, 2, 10, QChar('0'))));

        TiroirWindowFixture f(dir.path(), dir.path(), QStringLiteral("grid"), QSize(1100, 640), 12);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        const int across = f.pane->property("gridColumns").toInt();
        QVERIFY2(across > 1 && across < 12, qPrintable(QString::number(across)));
        const auto cursor = [&] { return f.pane->property("currentIndex").toInt(); };

        // l and h go beside, j and k a row down and up.
        typeText(f.window, "gg");
        QTRY_COMPARE(cursor(), 0);
        typeText(f.window, "l");
        QTRY_COMPARE(cursor(), 1);
        typeText(f.window, "j");
        QTRY_COMPARE(cursor(), 1 + across);
        typeText(f.window, "k");
        QTRY_COMPARE(cursor(), 1);
        typeText(f.window, "h");
        QTRY_COMPARE(cursor(), 0);
        // k on the top row and h on the first tile stay; so does j on the last row.
        typeText(f.window, "kh");
        QTRY_COMPARE(cursor(), 0);
        QCOMPARE(f.backend->path(), dir.path());
        typeText(f.window, "G");
        QTRY_COMPARE(cursor(), 11);
        typeText(f.window, "j");
        QTRY_COMPARE(cursor(), 11);

        // o opens the folder, Backspace comes back.
        typeText(f.window, "o");
        QTRY_COMPARE(f.backend->path(), dir.filePath("d11"));
        QTest::keyClick(f.window, Qt::Key_Backspace);
        QTRY_COMPARE(f.backend->path(), dir.path());
    }

    void ctrlHAndCtrlLMoveBetweenSidebarAndFiles()
    {
        QTemporaryDir dir;
        write(dir.filePath("a.txt"), "a");

        TiroirWindowFixture f(dir.path(), dir.path(), QStringLiteral("trio"), QSize(1100, 640), 1);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        QQuickItem *sidebar = nullptr;
        QTRY_VERIFY((sidebar = findVisibleItem(f.window->contentItem(), [](QQuickItem *item) {
            return item->property("gPending").isValid() && item->property("rows").isValid();
        })) != nullptr);
        const int rows = sidebar->property("rows").toList().size();
        QVERIFY(rows > 2);

        // Ctrl+H to the sidebar, where j, k, gg and G move; Ctrl+L back.
        QTest::keyClick(f.window, Qt::Key_H, Qt::ControlModifier);
        QTRY_VERIFY(sidebar->hasActiveFocus());
        QVERIFY(!f.pane->property("keys").toBool());
        typeText(f.window, "gg");
        QTRY_COMPARE(sidebar->property("cursor").toInt(), 0);
        typeText(f.window, "jj");
        QTRY_COMPARE(sidebar->property("cursor").toInt(), 2);
        typeText(f.window, "k");
        QTRY_COMPARE(sidebar->property("cursor").toInt(), 1);
        typeText(f.window, "G");
        QTRY_COMPARE(sidebar->property("cursor").toInt(), rows - 1);
        QTest::keyClick(f.window, Qt::Key_L, Qt::ControlModifier);
        QTRY_VERIFY(f.pane->property("keys").toBool());

        // h goes back without opening anything; l opens the row and goes back.
        QTest::keyClick(f.window, Qt::Key_H, Qt::ControlModifier);
        QTRY_VERIFY(sidebar->hasActiveFocus());
        typeText(f.window, "h");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        QCOMPARE(f.backend->path(), dir.path());
        QTest::keyClick(f.window, Qt::Key_H, Qt::ControlModifier);
        QTRY_VERIFY(sidebar->hasActiveFocus());
        typeText(f.window, "ggl");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        QTRY_VERIFY(f.backend->path() != dir.path());
    }

    void dialogsAreAnsweredFromTheKeyboard()
    {
        QTemporaryDir dir;
        write(dir.filePath("a.txt"), "a");

        TiroirWindowFixture f(dir.path(), dir.path(), QStringLiteral("list"), QSize(1100, 640), 1);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());

        const auto focused = [&] {
            QQuickItem *item = f.window->activeFocusItem();
            return item ? item->property("text").toString() : QString();
        };

        // D asks first; h and l, as the arrows, go between the buttons.
        typeText(f.window, "D");
        QTRY_COMPARE(focused(), QString("Delete"));
        typeText(f.window, "h");
        QTRY_COMPARE(focused(), QString("Cancel"));
        QTest::keyClick(f.window, Qt::Key_Right);
        QTRY_COMPARE(focused(), QString("Delete"));
        // n cancels and leaves the file; y deletes it.
        typeText(f.window, "n");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        QVERIFY(QFile::exists(dir.filePath("a.txt")));
        typeText(f.window, "D");
        QTRY_COMPARE(focused(), QString("Delete"));
        typeText(f.window, "y");
        QTRY_VERIFY(!QFile::exists(dir.filePath("a.txt")));
    }

    void findMovesTheCursorToMatchingNames()
    {
        QTemporaryDir dir;
        for (const char *name : {"apple", "banana", "cherry", "grape", "papaya"})
            write(dir.filePath(QString::fromLatin1(name)), "x");

        TiroirWindowFixture f(dir.path(), dir.path(), QStringLiteral("list"), QSize(1100, 640), 5);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        FolderModel *m = f.backend->folder();
        const auto cursorName = [&] { return m->get(f.pane->property("currentIndex").toInt()).value("name").toString(); };
        typeText(f.window, "gg");
        QTRY_COMPARE(cursorName(), QString("apple"));

        // / goes to the first name that holds what's typed, as it's typed;
        // Escape puts the cursor back.
        typeText(f.window, "/");
        QTRY_VERIFY(f.pane->property("typing").toBool());
        typeText(f.window, "ch");
        QTRY_COMPARE(cursorName(), QString("cherry"));
        QCOMPARE(m->finding(), QString("ch"));
        QTest::keyClick(f.window, Qt::Key_Escape);
        QTRY_COMPARE(cursorName(), QString("apple"));
        QCOMPARE(m->finding(), QString());

        // Enter keeps it for n and N, which go round the ends.
        typeText(f.window, "/");
        QTRY_VERIFY(f.pane->property("typing").toBool());
        typeText(f.window, "a");
        QTRY_COMPARE(f.pane->property("findCount").toInt(), 4);
        QCOMPARE(cursorName(), QString("apple"));
        QTest::keyClick(f.window, Qt::Key_Return);
        QTRY_VERIFY(f.pane->property("keys").toBool());
        typeText(f.window, "n");
        QTRY_COMPARE(cursorName(), QString("banana"));
        typeText(f.window, "n");
        QTRY_COMPARE(cursorName(), QString("grape"));
        typeText(f.window, "N");
        QTRY_COMPARE(cursorName(), QString("banana"));
        typeText(f.window, "NN");
        QTRY_COMPARE(cursorName(), QString("papaya"));
        // The rows mark the part that matched.
        QVERIFY(findVisibleItem(f.window->contentItem(), [](QQuickItem *item) {
            const QString text = item->property("text").toString();
            return text.startsWith("p<b><u>") && text.endsWith("</u></b>paya");
        }));

        // ? looks upward, and a capital makes it mind case.
        typeText(f.window, "?");
        QTRY_VERIFY(f.pane->property("typing").toBool());
        typeText(f.window, "B");
        QTRY_COMPARE(f.pane->property("findCount").toInt(), 0);
        QTest::keyClick(f.window, Qt::Key_Escape);
        QTRY_COMPARE(cursorName(), QString("papaya"));
        typeText(f.window, "?");
        QTRY_VERIFY(f.pane->property("typing").toBool());
        typeText(f.window, "e");
        QTRY_COMPARE(cursorName(), QString("grape"));
        QTest::keyClick(f.window, Qt::Key_Return);
        QTRY_VERIFY(f.pane->property("keys").toBool());
        // Escape lets go of it.
        QTest::keyClick(f.window, Qt::Key_Escape);
        QTRY_COMPARE(m->finding(), QString());
    }

    void searchInsideFilesShowsTheLineFound()
    {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath("deep/er"));
        write(dir.filePath("one.txt"), "nothing here\n");
        write(dir.filePath("deep/two.txt"), "first\nthe Needle is here\n");
        write(dir.filePath("deep/er/three.md"), "a needle again\n");

        TiroirWindowFixture f(dir.path(), dir.path(), QStringLiteral("list"), QSize(1100, 640), 2);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        FolderModel *m = f.backend->folder();

        // S looks inside the files below, ignoring case for a word in small
        // letters, and each file found says its line.
        typeText(f.window, "S");
        QTRY_VERIFY(m->searchContents());
        typeText(f.window, "needle");
        QTest::keyClick(f.window, Qt::Key_Return);
        QTRY_COMPARE(m->query(), QString("needle"));
        QTRY_COMPARE(m->count(), 2);
        QTRY_VERIFY(!m->loading());
        QStringList names, lines;
        for (int i = 0; i < m->count(); ++i) {
            names << m->get(i).value("name").toString();
            lines << m->get(i).value("found").toString();
        }
        names.sort();
        lines.sort();
        QCOMPARE(names, QStringList({"deep/er/three.md", "deep/two.txt"}));
        QCOMPARE(lines, QStringList({"1: a needle again", "2: the Needle is here"}));

        // Ctrl+S ends it, and the next search looks at names again.
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        QTest::keyClick(f.window, Qt::Key_S, Qt::ControlModifier);
        QTRY_COMPARE(m->query(), QString());
        QVERIFY(!m->searchContents());
        QTRY_COMPARE(m->count(), 2);
    }

    void jumpsGoWhereWhatsTypedLeads()
    {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath("alpha/deep"));
        QVERIFY(QDir(dir.path()).mkpath("beta/remembered"));
        write(dir.filePath("alpha/deep/target.txt"), "t");
        write(dir.filePath("alpha/other.txt"), "o");

        TiroirWindowFixture f(dir.path(), dir.path(), QStringLiteral("list"), QSize(1100, 640), 2);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        FolderModel *m = f.backend->folder();
        const auto cursorName = [&] { return m->get(f.pane->property("currentIndex").toInt()).value("name").toString(); };

        // z picks among everything below, and goes to a file in its folder.
        typeText(f.window, "z");
        QTRY_VERIFY(f.pane->property("asking").toBool());
        typeText(f.window, "trgt");
        QTRY_COMPARE(Jumper::instance()->matches("trgt").size(), 1);
        QTest::qWait(300);
        QTest::keyClick(f.window, Qt::Key_Return);
        QTRY_COMPARE(f.backend->path(), dir.filePath("alpha/deep"));
        QTRY_COMPARE(cursorName(), QString("target.txt"));
        QTRY_VERIFY(f.pane->property("keys").toBool());

        // Z picks among the folders zoxide remembers.
        QCOMPARE(QProcess::execute("zoxide", {"add", "--", dir.filePath("beta/remembered")}), 0);
        typeText(f.window, "Z");
        QTRY_VERIFY(f.pane->property("asking").toBool());
        typeText(f.window, "remem");
        QTRY_VERIFY(!Jumper::instance()->loading());
        QTest::qWait(300);
        QTest::keyClick(f.window, Qt::Key_Return);
        QTRY_COMPARE(f.backend->path(), dir.filePath("beta/remembered"));

        // Without the tool, the picker says which package to install.
        const QString zoxide = Jumper::zoxide;
        Jumper::zoxide = QStringLiteral("tiroir-no-such-zoxide");
        typeText(f.window, "Z");
        QTRY_VERIFY(Jumper::instance()->error().contains("zoxide package"));
        Jumper::zoxide = zoxide;
        QTest::keyClick(f.window, Qt::Key_Escape);
        QTRY_VERIFY(!f.pane->property("asking").toBool());
    }

    void jumpsRankCloseLettersFirst()
    {
        QVERIFY(Jumper::score("src/b/a/r.cpp", "bar", false) >= 0);
        QVERIFY(Jumper::score("src/foo/bar.cpp", "bar", false) > Jumper::score("src/b/a/r.cpp", "bar", false));
        QCOMPARE(Jumper::score("src/foo.cpp", "bar", false), -1);
        QCOMPARE(Jumper::score("Bar.cpp", "bar", true), -1);
        // Words in any order.
        QVERIFY(Jumper::score("music/live/jazz.flac", "jazz live", false) >= 0);
    }

    void gtGoesToTheTrash()
    {
        QTemporaryDir dir;
        write(dir.filePath("a.txt"), "a");
        TiroirWindowFixture f(dir.path(), dir.path(), QStringLiteral("list"), QSize(1100, 640), 1);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        typeText(f.window, "gt");
        QTRY_COMPARE(f.backend->path(), QDir::cleanPath(FileOps::homeTrash() + "/files"));
    }

    void tabsKeepTheirOwnFolderCursorAndView()
    {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath("sub"));
        write(dir.filePath("a.txt"), "a");
        write(dir.filePath("b.txt"), "b");
        write(dir.filePath("sub/inside.txt"), "i");

        TiroirWindowFixture f(dir.path(), dir.path(), QStringLiteral("list"), QSize(1100, 640), 3);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());

        const auto active = [&] { return f.window->property("activePane").value<QQuickItem *>(); };
        const auto index = [&] { return f.window->property("tabIndex").toInt(); };
        const auto count = [&] { return f.window->property("tabs").value<QJSValue>().property("length").toInt(); };
        const auto backendOf = [](QQuickItem *pane) { return pane->property("paneBackend").value<Backend *>(); };
        const auto cursorOn = [&](QQuickItem *pane) {
            return backendOf(pane)->folder()->get(pane->property("currentIndex").toInt()).value("name").toString();
        };
        QQuickItem *first = f.pane;
        typeText(f.window, "ggj");
        QTRY_COMPARE(cursorOn(first), QString("b.txt"));

        // t t: another tab on this folder, the cursor on the same item.
        typeText(f.window, "tt");
        QTRY_COMPARE(count(), 2);
        QCOMPARE(index(), 1);
        QQuickItem *second = active();
        QVERIFY(second != first);
        QVERIFY(!first->isVisible());
        QTRY_COMPARE(backendOf(second)->path(), dir.path());
        QTRY_COMPARE(cursorOn(second), QString("b.txt"));
        QTRY_VERIFY(second->property("keys").toBool());

        // The strip shows with two tabs, naming each by its folder.
        const auto label = [&](const QString &text) {
            return findVisibleItem(f.window->contentItem(), [&](QQuickItem *item) {
                return item->objectName() == "tabLabel" && item->property("text").toString() == text;
            });
        };
        const QString folder = backendOf(first)->title();
        QTRY_VERIFY(label("2  " + folder));

        // Each goes its own way, with its own view.
        typeText(f.window, "G");
        typeText(f.window, "o");
        QTRY_COMPARE(backendOf(second)->path(), dir.filePath("sub"));
        QCOMPARE(backendOf(first)->path(), dir.path());
        QTest::keyClick(f.window, Qt::Key_3, Qt::ControlModifier);
        QTRY_COMPARE(second->property("viewMode").toString(), QString("grid"));
        QCOMPARE(first->property("viewMode").toString(), QString("list"));

        // 1 to 9, [ and ] go between them, and the cursor stays where it was.
        typeText(f.window, "1");
        QTRY_COMPARE(active(), first);
        QTRY_VERIFY(first->property("keys").toBool());
        QCOMPARE(cursorOn(first), QString("b.txt"));
        typeText(f.window, "]");
        QTRY_COMPARE(active(), second);
        typeText(f.window, "]");
        QTRY_COMPARE(active(), first);
        typeText(f.window, "[");
        QTRY_COMPARE(active(), second);

        // { and } move the tab shown, stopping at the ends.
        typeText(f.window, "{");
        QTRY_COMPARE(index(), 0);
        typeText(f.window, "{");
        QCOMPARE(index(), 0);
        typeText(f.window, "}");
        QTRY_COMPARE(index(), 1);

        // t r names it.
        typeText(f.window, "tr");
        QTRY_VERIFY(second->property("asking").toBool());
        typeText(f.window, "work");
        QTest::keyClick(f.window, Qt::Key_Return);
        QTRY_COMPARE(second->property("tabName").toString(), QString("work"));
        QTRY_VERIFY(label("2  work"));
        QTRY_VERIFY(second->property("keys").toBool());

        // Ctrl+W closes it; with one tab the strip goes.
        QPointer<QQuickItem> closed = second;
        QTest::keyClick(f.window, Qt::Key_W, Qt::ControlModifier);
        QTRY_COMPARE(count(), 1);
        QCOMPARE(active(), first);
        QTRY_VERIFY(!closed);
        QVERIFY(!label("1  " + folder));
        QTRY_VERIFY(first->property("keys").toBool());

        // The first tab closes like any other.
        typeText(f.window, "tt");
        QTRY_COMPARE(count(), 2);
        second = active();
        QTRY_VERIFY(second->property("keys").toBool());
        typeText(f.window, "1");
        QTRY_COMPARE(active(), first);
        QPointer<QQuickItem> wasFirst = first;
        QTest::keyClick(f.window, Qt::Key_W, Qt::ControlModifier);
        QTRY_VERIFY(!wasFirst);
        QCOMPARE(count(), 1);
        QCOMPARE(active(), second);
        QTRY_VERIFY(second->property("keys").toBool());
        typeText(f.window, "gg");
        QTRY_COMPARE(cursorOn(second), QString("a.txt"));

        // Nine at most.
        for (int i = 0; i < 9; ++i) {
            typeText(f.window, "tt");
            QTRY_VERIFY(active()->property("keys").toBool());
        }
        QCOMPARE(count(), 9);

        // The last tab's Ctrl+W closes the window.
        for (int i = 0; i < 8; ++i) {
            QTest::keyClick(f.window, Qt::Key_W, Qt::ControlModifier);
            QTRY_VERIFY(active()->property("keys").toBool());
        }
        QCOMPARE(count(), 1);
        QTest::keyClick(f.window, Qt::Key_W, Qt::ControlModifier);
        QTRY_VERIFY(!f.window);
    }

    void keysTypedStraightAfterANewTabAreNotLost()
    {
        QTemporaryDir dir;
        write(dir.filePath("a.txt"), "a");

        TiroirWindowFixture f(dir.path(), dir.path(), QStringLiteral("trio"), QSize(1100, 640), 1);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        // No waiting between keys: a lost first key of a sequence would
        // leave its second to act alone.
        const auto count = [&] { return f.window->property("tabs").value<QJSValue>().property("length").toInt(); };
        typeText(f.window, "tttt");
        QCOMPARE(count(), 3);

        // Nor between the two keys of a sequence, a moment apart, while a
        // new tab is still settling in.
        for (const char *key : {"t", "t", "t", "t"}) {
            typeText(f.window, QString::fromLatin1(key));
            QTest::qWait(300);
        }
        QCOMPARE(count(), 5);
    }

    void aTabThatNeedsAnAnswerComesForward()
    {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath("sub"));
        write(dir.filePath("a.txt"), "a");
        write(dir.filePath("sub/a.txt"), "other");

        TiroirWindowFixture f(dir.path(), dir.path(), QStringLiteral("list"), QSize(1100, 640), 2);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        const auto active = [&] { return f.window->property("activePane").value<QQuickItem *>(); };

        typeText(f.window, "ggy");
        typeText(f.window, "tt");
        QTRY_VERIFY(active() != f.pane);
        QTRY_VERIFY(active()->property("keys").toBool());

        // The first tab, out of sight, meets a name already there.
        auto *ops = f.pane->property("paneFileOps").value<FileOps *>();
        ops->paste(dir.filePath("sub"));
        QTRY_COMPARE(active(), f.pane);
        QTRY_VERIFY(f.pane->property("asking").toBool());
        QTest::keyClick(f.window, Qt::Key_Escape);
        QTRY_VERIFY(f.pane->property("keys").toBool());
    }

    void shellSubstitutionsAreYazis()
    {
        const auto tab = [](const QStringList &selected, const QString &hovered) {
            return QVariantMap{{"selected", selected}, {"hovered", hovered}};
        };
        const QVariantList tabs{tab({"/d/a b.txt", "/d/it's"}, "/d/it's"), tab({"/e/x"}, "/e/x")};
        const auto splat = [&](const QString &run, int at = 0) { return ShellCommand::splat(run, tabs, at, {"/y/one", "/y/two"}); };

        // Quoted for sh, one space between files.
        QCOMPARE(splat("ls %s"), QString("ls '/d/a b.txt' '/d/it'\\''s'"));
        QCOMPARE(splat("cp %s1 here"), QString("cp '/d/a b.txt' here"));
        QCOMPARE(splat("echo %s2 %s9"), QString("echo '/d/it'\\''s' ''"));
        QCOMPARE(splat("echo %h"), QString("echo '/d/it'\\''s'"));
        QCOMPARE(splat("cd %d1"), QString("cd '/d'"));
        QCOMPARE(splat("mv %y here"), QString("mv '/y/one' '/y/two' here"));
        // The same letter, capital, and a literal percent sign.
        QCOMPARE(splat("echo %S1"), QString("echo '/d/a b.txt'"));
        QCOMPARE(splat("echo 100%% %z"), QString("echo 100% %z"));
        // The next and previous tab's files, none where there's no such tab.
        QCOMPARE(splat("echo %ts"), QString("echo '/e/x'"));
        QCOMPARE(splat("echo %Ts", 1), QString("echo '/d/a b.txt' '/d/it'\\''s'"));
        QCOMPARE(splat("echo %ts", 1), QString("echo "));
        // A trailing percent sign is only that.
        QCOMPARE(splat("echo 5%"), QString("echo 5%"));
    }

    void shellRunsWhatItShowsAndFailsWithWhatItSaid()
    {
        QTemporaryDir dir;
        write(dir.filePath("a.txt"), "a");
        write(dir.filePath("b.txt"), "b");

        // A terminal that only runs what it's given, for the commands that
        // want one.
        const QString terminal = dir.filePath("terminal");
        write(terminal, "#!/bin/sh\nexec \"$@\"\n");
        QFile::setPermissions(terminal, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
        const QString before = FileOps::terminalProgram;
        FileOps::terminalProgram = terminal;
        const auto restore = qScopeGuard([&] { FileOps::terminalProgram = before; });

        TiroirWindowFixture f(dir.path(), dir.path(), QStringLiteral("list"), QSize(1100, 640), 3);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        const QString from = dir.path();

        // ; asks first, showing the command as sh will read it.
        typeText(f.window, "gg");
        typeText(f.window, ";");
        QTRY_VERIFY(f.pane->property("asking").toBool());
        typeText(f.window, "cp %h %h.copy");
        auto *shown = f.pane->findChild<QQuickItem *>(QStringLiteral("shellExpanded"));
        QVERIFY(shown);
        QTRY_VERIFY(shown->property("text").toString().contains("'" + from + "/a.txt'"));
        QVERIFY(!QFile::exists(dir.filePath("a.txt.copy")));
        // Escape runs nothing.
        QTest::keyClick(f.window, Qt::Key_Escape);
        QTRY_VERIFY(!f.pane->property("asking").toBool());
        QVERIFY(!QFile::exists(dir.filePath("a.txt.copy")));
        QTRY_VERIFY(f.pane->property("keys").toBool());

        // Enter runs it, in the folder, as a task.
        typeText(f.window, ";");
        QTRY_VERIFY(f.pane->property("asking").toBool());
        typeText(f.window, "cp %h %h.copy");
        QTest::keyClick(f.window, Qt::Key_Return);
        QTRY_VERIFY(QFile::exists(dir.filePath("a.txt.copy")));
        QTRY_VERIFY(f.pane->property("keys").toBool());

        // A command that fails is kept in the task manager with what it said.
        typeText(f.window, ";");
        QTRY_VERIFY(f.pane->property("asking").toBool());
        typeText(f.window, "echo no such luck >&2; exit 3");
        QTest::keyClick(f.window, Qt::Key_Return);
        QTRY_VERIFY(Tasks::instance()->failed() > 0);
        bool said = false;
        for (const QVariant &task : Tasks::instance()->list())
            if (task.toMap().value("errors").toStringList().join(' ').contains("no such luck"))
                said = true;
        QVERIFY(said);

        // : runs it in the terminal, and the task lasts as long as that does.
        QTRY_VERIFY(f.pane->property("keys").toBool());
        typeText(f.window, ":");
        QTRY_VERIFY(f.pane->property("asking").toBool());
        typeText(f.window, "touch from-terminal");
        QTest::keyClick(f.window, Qt::Key_Return);
        QTRY_VERIFY(QFile::exists(dir.filePath("from-terminal")));

        // Without a terminal installed, it says so.
        QTRY_VERIFY(f.pane->property("keys").toBool());
        FileOps::terminalProgram = QStringLiteral("tiroir-no-such-terminal");
        typeText(f.window, ":");
        QTRY_VERIFY(f.pane->property("asking").toBool());
        typeText(f.window, "true");
        QTest::keyClick(f.window, Qt::Key_Return);
        QTRY_VERIFY(f.backend->message().contains("xdg-terminal-exec"));
    }

    void bulkRenameAndCreateAskThenDoItAsOneUndo()
    {
        QTemporaryDir dir, tools;
        for (const char *name : {"a.txt", "b.txt", "c.txt"})
            write(dir.filePath(name), name);

        // A terminal that only runs what it's given, and editors that do what
        // a person would in a few seconds.
        const auto script = [&](const QString &name, const QString &body) {
            const QString path = tools.filePath(name);
            write(path, ("#!/bin/sh\n" + body + "\n").toUtf8());
            QFile::setPermissions(path, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
            return path;
        };
        const QString terminal = script("terminal", "exec \"$@\"");
        const QString before = FileOps::terminalProgram;
        const QByteArray editorBefore = qgetenv("EDITOR");
        FileOps::terminalProgram = terminal;
        const auto restore = qScopeGuard([&] {
            FileOps::terminalProgram = before;
            qputenv("EDITOR", editorBefore);
        });

        TiroirWindowFixture f(dir.path(), dir.path(), QStringLiteral("list"), QSize(1100, 640), 3);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        auto *ops = f.pane->property("paneFileOps").value<FileOps *>();
        QVERIFY(ops);
        const auto exists = [&](const char *name) { return QFileInfo::exists(dir.filePath(name)); };

        // With a, b and c selected, r edits the names, and says what it will
        // do before it does it.
        qputenv("EDITOR", script("rename-editor", "sed -i 's/^\\(.*\\)\\.txt$/new_\\1.md/' \"$1\"").toUtf8());
        QTest::keyClick(f.window, Qt::Key_A, Qt::ControlModifier);
        typeText(f.window, "r");
        QTRY_VERIFY(f.pane->property("asking").toBool());
        QVERIFY(exists("a.txt"));
        // n leaves them as they were.
        typeText(f.window, "n");
        QTRY_VERIFY(!f.pane->property("asking").toBool());
        QVERIFY(exists("a.txt") && !exists("new_a.md"));
        QTRY_VERIFY(f.pane->property("keys").toBool());

        typeText(f.window, "r");
        QTRY_VERIFY(f.pane->property("asking").toBool());
        typeText(f.window, "y");
        QTRY_VERIFY(exists("new_a.md") && exists("new_b.md") && exists("new_c.md"));
        QVERIFY(!exists("a.txt"));
        // One undo puts all three back.
        QTRY_VERIFY(f.pane->property("keys").toBool());
        QTRY_COMPARE(ops->undoName(), QString("Undo Rename"));
        ops->undo();
        QTRY_VERIFY(exists("a.txt") && exists("b.txt") && exists("c.txt") && !exists("new_a.md"));
        QTRY_VERIFY(ops->busy().isEmpty());

        // An editor that leaves nothing changed renames nothing, and a name
        // that's taken is said, not overwritten.
        QTRY_VERIFY(f.pane->property("keys").toBool());
        qputenv("EDITOR", script("clash-editor", "sed -i 's/^a\\.txt$/b.txt/' \"$1\"").toUtf8());
        QTest::keyClick(f.window, Qt::Key_A, Qt::ControlModifier);
        typeText(f.window, "r");
        QTRY_VERIFY(f.pane->property("asking").toBool());
        typeText(f.window, "y");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        QTRY_VERIFY(Tasks::instance()->failed() > 0);
        QCOMPARE(QFile(dir.filePath("b.txt")).size(), qint64(5));
        QVERIFY(exists("a.txt"));

        // A makes what's typed, folders for what ends with /, and what's in
        // folders that aren't there yet.
        qputenv("EDITOR", script("create-editor", "printf 'made.txt\\nsub/deep.txt\\nfolder/\\n' > \"$1\"").toUtf8());
        typeText(f.window, "A");
        QTRY_VERIFY(f.pane->property("asking").toBool());
        QVERIFY(!exists("made.txt"));
        typeText(f.window, "y");
        QTRY_VERIFY(exists("made.txt") && exists("sub/deep.txt") && QFileInfo(dir.filePath("folder")).isDir());
        // One undo for all of it. (Undoing a new file trashes it, which a
        // folder under /tmp can't do, so it's named here and not run.)
        QTRY_COMPARE(ops->undoName(), QString("Undo New File"));
    }

    void openRulesAreTheUsersAndTakeFilesTogetherOrOneByOne()
    {
        QTemporaryDir dir;
        write(dir.filePath("yazi.toml"),
              "[opener]\n"
              "pics = [ { run = 'viewer %s', desc = 'Viewer', block = true } ]\n"
              "each = [ { run = 'one %s1', for = 'linux' }, { run = 'win %s', for = 'windows' } ]\n"
              "[open]\n"
              "prepend_rules = [ { mime = '{image,video}/*', use = 'pics' } ]\n"
              "append_rules = [ { url = '*.log', use = [ 'each' ] }, { url = '/srv/**', use = 'each' } ]\n");
        write(dir.filePath("a.png"), QByteArray::fromHex("89504e470d0a1a0a"));
        write(dir.filePath("b.log"), "log");
        write(dir.filePath("c.txt"), "text");
        YaziConfig config(dir.path());
        QVERIFY2(config.error().isEmpty(), qPrintable(config.error()));

        // The first rule that matches, by type or by name; what no rule names
        // is the desktop's.
        const QVariantList pictures = config.openersFor(dir.filePath("a.png"));
        QCOMPARE(pictures.size(), 1);
        QCOMPARE(pictures.first().toMap().value("run").toString(), QString("viewer %s"));
        QCOMPARE(pictures.first().toMap().value("desc").toString(), QString("Viewer"));
        QVERIFY(pictures.first().toMap().value("block").toBool());
        // Another system's opener is left out.
        const QVariantList logs = config.openersFor(dir.filePath("b.log"));
        QCOMPARE(logs.size(), 1);
        QCOMPARE(logs.first().toMap().value("run").toString(), QString("one %s1"));
        QVERIFY(config.openersFor(dir.filePath("c.txt")).isEmpty());
        QVERIFY(config.openersFor("/srv/a/b/c").size() == 1);

        // A %s with no number is every file at once.
        QVERIFY(ShellCommand::spread("viewer %s"));
        QVERIFY(ShellCommand::spread("ls %d %ts"));
        QVERIFY(!ShellCommand::spread("one %s1"));
        QVERIFY(!ShellCommand::spread("echo %h 100%%"));
    }

    void yaziTomlIsReadOverThePreset()
    {
        QTemporaryDir dir;
        YaziConfig config(dir.path());
        QVERIFY2(config.error().isEmpty(), qPrintable(config.error()));
        QCOMPARE(config.ratio(), (QVariantList{1, 4, 3}));
        QCOMPARE(config.linemode(), QString("none"));
        QCOMPARE(config.scrolloff(), 5);

        // The user's keys replace the preset's one by one, live.
        QSignalSpy changed(&config, &YaziConfig::changed);
        write(dir.filePath("yazi.toml"), "[mgr]\nratio = [0, 1, 1]\nlinemode = \"size\"\n");
        QTRY_VERIFY(!changed.isEmpty());
        QTRY_COMPARE(config.ratio(), (QVariantList{0, 1, 1}));
        QCOMPARE(config.linemode(), QString("size"));
        QCOMPARE(config.scrolloff(), 5);

        // A value of the wrong kind says where, and the preset's stands.
        write(dir.filePath("yazi.toml"), "[mgr]\n\nratio = [1, 2]\nscrolloff = 2\n");
        QTRY_VERIFY(config.error().contains("yazi.toml:3"));
        QVERIFY(config.error().contains("ratio"));
        QCOMPARE(config.ratio(), (QVariantList{1, 4, 3}));
        QCOMPARE(config.scrolloff(), 2);

        QVERIFY(QFile::remove(dir.filePath("yazi.toml")));
        QTRY_VERIFY(config.error().isEmpty());
        QCOMPARE(config.scrolloff(), 5);
    }

    void sortsTurnAroundAndByExtension()
    {
        const auto entry = [](const QString &name, qint64 size, bool isDir = false) {
            FolderModel::Entry e;
            e.name = name;
            e.size = size;
            e.isDir = isDir;
            e.extension = isDir ? QString() : QFileInfo(name).suffix().toUpper();
            return e;
        };
        const QVector<FolderModel::Entry> all{entry("b.txt", 30), entry("a.png", 10), entry("c.md", 20),
                                              entry("dir", 0, true)};
        const auto sorted = [&](const QString &mode, bool foldersFirst) {
            QVector<FolderModel::Entry> entries = all;
            FolderModel::sortEntries(entries, mode, QLocale(QLocale::English), foldersFirst);
            QStringList names;
            for (const auto &e : entries)
                names << e.name;
            return names;
        };
        QVERIFY(FolderModel::isSortMode("size-reverse"));
        QVERIFY(FolderModel::isSortMode("extension"));
        QVERIFY(!FolderModel::isSortMode("random"));
        QVERIFY(!FolderModel::isSortMode("-reverse"));
        QCOMPARE(sorted("name", false), (QStringList{"a.png", "b.txt", "c.md", "dir"}));
        QCOMPARE(sorted("name-reverse", false), (QStringList{"dir", "c.md", "b.txt", "a.png"}));
        // Folders stay first when they come first, whichever way round.
        QCOMPARE(sorted("name-reverse", true), (QStringList{"dir", "c.md", "b.txt", "a.png"}));
        QCOMPARE(sorted("size", true), (QStringList{"dir", "b.txt", "c.md", "a.png"}));
        QCOMPARE(sorted("size-reverse", true), (QStringList{"dir", "a.png", "c.md", "b.txt"}));
        QCOMPARE(sorted("extension", false), (QStringList{"dir", "c.md", "a.png", "b.txt"}));
        QCOMPARE(sorted("extension-reverse", false), (QStringList{"b.txt", "a.png", "c.md", "dir"}));
    }

    void threeColumnsShowAboveHereAndInside()
    {
        QTemporaryDir root;
        const QString dir = root.filePath("here");
        QVERIFY(QDir().mkpath(dir + "/sub"));
        write(root.filePath("beside.txt"), "x");
        write(dir + "/big.txt", QByteArray(3000, 'x'));
        write(dir + "/small.md", "x");
        write(dir + "/sub/inner.txt", "x");
        QVERIFY(QFile::link(dir + "/sub", dir + "/link"));

        TiroirWindowFixture f(root.path(), dir, QStringLiteral("trio"), QSize(1200, 640), 4);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        FolderModel *m = f.backend->folder();
        const auto cursorName = [&] { return m->get(f.pane->property("currentIndex").toInt()).value("name").toString(); };
        const auto listOf = [&](const QString &path) -> QQuickItem * {
            for (QQuickItem *item : f.pane->findChildren<QQuickItem *>()) {
                if (!item->inherits("QQuickListView") || !item->isVisible())
                    continue;
                auto *model = item->property("model").value<FolderModel *>();
                if (model && model->path() == path)
                    return item;
            }
            return nullptr;
        };

        // The folder above, the folder here and, for a folder under the
        // cursor, what's inside it, in widths of 1:4:3.
        QTRY_VERIFY(listOf(root.path()));
        const qreal aboveWidth = listOf(root.path())->width();
        QVERIFY(listOf(dir));
        QVERIFY(qAbs(listOf(dir)->width() - 4 * aboveWidth) <= 4);
        typeText(f.window, "gg");
        QTRY_COMPARE(cursorName(), QString("big.txt"));
        typeText(f.window, "G");
        QTRY_COMPARE(cursorName(), QString("sub"));
        QTRY_VERIFY(listOf(dir + "/sub"));
        QVERIFY(qAbs(listOf(dir + "/sub")->width() - 3 * aboveWidth) <= 4);

        // The status line: the mode (yazi's, visual or not), the position.
        auto *position = f.pane->findChild<QQuickItem *>(QStringLiteral("statusPosition"));
        auto *mode = f.pane->findChild<QQuickItem *>(QStringLiteral("statusMode"));
        QVERIFY(position && mode);
        QTRY_COMPARE(position->property("text").toString(), QString("4/4"));
        QCOMPARE(mode->property("mode").toString(), QString("NOR"));
        typeText(f.window, "gg");
        QTest::keyClick(f.window, Qt::Key_Space);
        QTRY_COMPARE(position->property("text").toString(), QString("2/4"));
        QCOMPARE(mode->property("mode").toString(), QString("NOR"));
        typeText(f.window, "v");
        QTRY_COMPARE(mode->property("mode").toString(), QString("SEL"));
        typeText(f.window, "V");
        QTRY_COMPARE(mode->property("mode").toString(), QString("UNS"));
        QTest::keyClick(f.window, Qt::Key_Escape);
        QTRY_COMPARE(mode->property("mode").toString(), QString("NOR"));
        QTest::keyClick(f.window, Qt::Key_Escape);

        // , and a letter sort, as yazi's keys say; s also shows the sizes.
        typeText(f.window, ",s");
        QTRY_COMPARE(m->sortMode(), QString("size-reverse"));
        QCOMPARE(f.pane->property("linemode").toString(), QString("size"));
        // Sorting makes the rows anew, so the row is looked for each time.
        const auto saidOfBig = [&]() -> QString {
            QQuickItem *row = findVisibleItem(listOf(dir), [](QQuickItem *item) {
                return item->property("name").toString() == "big.txt" && item->property("linemode").isValid();
            });
            QQuickItem *said = row ? row->findChild<QQuickItem *>(QStringLiteral("linemode")) : nullptr;
            return said && said->isVisible() ? said->property("text").toString() : QString();
        };
        QTRY_VERIFY(saidOfBig().contains("3"));
        typeText(f.window, ",S");
        QTRY_COMPARE(m->sortMode(), QString("size"));
        typeText(f.window, ",a");
        QTRY_COMPARE(m->sortMode(), QString("name"));
        // m and a letter change only what's shown.
        typeText(f.window, "mp");
        QTRY_VERIFY(saidOfBig().startsWith("-rw"));
        typeText(f.window, "mn");
        QTRY_VERIFY(saidOfBig().isEmpty());

        // gf follows the link under the cursor to where it points.
        const int link = m->indexOf(QStringLiteral("link"));
        QVERIFY(link >= 0);
        typeText(f.window, "gg");
        for (int i = 0; i < link; ++i)
            typeText(f.window, "j");
        QTRY_COMPARE(cursorName(), QString("link"));
        typeText(f.window, "gf");
        QTRY_COMPARE(cursorName(), QString("sub"));
    }

    void visualModeYankAndPasteAsYazi()
    {
        // Replacing puts what was there in the trash, which /tmp has none of.
        QTemporaryDir data, dir;
        const auto restore = dataHomeAt(data.path());
        for (const char *name : {"a.txt", "b.txt", "c.txt", "d.txt", "e.txt"})
            write(dir.filePath(name), name);
        QVERIFY(QDir(dir.path()).mkpath("sub"));
        write(dir.filePath("sub/b.txt"), "old");

        TiroirWindowFixture f(dir.path(), dir.path(), QStringLiteral("trio"), QSize(1200, 640), 6);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        FolderModel *m = f.backend->folder();
        auto *ops = f.pane->property("paneFileOps").value<FileOps *>();
        QVERIFY(ops);
        const auto cursorName = [&] { return m->get(f.pane->property("currentIndex").toInt()).value("name").toString(); };
        const auto selectedNames = [&] {
            QStringList names;
            for (const QString &path : m->selectedPaths())
                names << QFileInfo(path).fileName();
            return names;
        };

        // v selects from where it started to the cursor, as it moves.
        typeText(f.window, "gg");
        QTRY_COMPARE(cursorName(), QString("a.txt"));
        typeText(f.window, "jvjj");
        QTRY_COMPARE(selectedNames(), (QStringList{"b.txt", "c.txt", "d.txt"}));
        typeText(f.window, "k");
        QTRY_COMPARE(selectedNames(), (QStringList{"b.txt", "c.txt"}));
        // Escape leaves visual mode and keeps what it selected.
        QTest::keyClick(f.window, Qt::Key_Escape);
        QCOMPARE(f.pane->property("visual").toString(), QString());
        typeText(f.window, "j");
        QTRY_COMPARE(cursorName(), QString("d.txt"));
        QCOMPARE(selectedNames(), (QStringList{"b.txt", "c.txt"}));
        // V takes rows out of the selection.
        typeText(f.window, "kV");
        QTRY_COMPARE(selectedNames(), (QStringList{"b.txt"}));
        QTest::keyClick(f.window, Qt::Key_Escape);

        // y copies what's selected, lets go of the selection and marks it.
        typeText(f.window, "y");
        QTRY_COMPARE(ops->copiedCount(), 1);
        QVERIFY(ops->isCopied(dir.filePath("b.txt")));
        QTRY_COMPARE(m->selectedCount(), 1);
        QTRY_VERIFY(findVisibleItem(f.window->contentItem(), [](QQuickItem *item) {
            return item->objectName() == "yankMarker" && item->parentItem()
                   && item->parentItem()->property("name").toString() == "b.txt";
        }));
        // Y lets go of the yank.
        typeText(f.window, "Y");
        QTRY_COMPARE(ops->copiedCount(), 0);

        // P pastes over what's there without asking; p would ask.
        typeText(f.window, "gg");
        QTRY_COMPARE(cursorName(), QString("a.txt"));
        typeText(f.window, "j");
        QTRY_COMPARE(cursorName(), QString("b.txt"));
        typeText(f.window, "y");
        QTRY_COMPARE(ops->copiedCount(), 1);
        typeText(f.window, "G");
        QTRY_COMPARE(cursorName(), QString("sub"));
        typeText(f.window, "l");
        QTRY_COMPARE(f.backend->path(), dir.filePath("sub"));
        typeText(f.window, "P");
        QTRY_COMPARE(QFile(dir.filePath("sub/b.txt")).size(), qint64(5));
        QVERIFY(ops->clash().isEmpty());
        QCOMPARE(QFile(data.filePath("Trash/files/b.txt")).size(), qint64(3));

        // - links to what's yanked, _ the same relatively.
        QVERIFY(QFile::remove(dir.filePath("sub/b.txt")));
        typeText(f.window, "-");
        QTRY_VERIFY(QFileInfo(dir.filePath("sub/b.txt")).isSymLink());
        QCOMPARE(QFileInfo(dir.filePath("sub/b.txt")).symLinkTarget(), dir.filePath("b.txt"));
        QVERIFY(QFile::remove(dir.filePath("sub/b.txt")));
        typeText(f.window, "_");
        QTRY_VERIFY(QFileInfo(dir.filePath("sub/b.txt")).isSymLink());
        QCOMPARE(QFile::symLinkTarget(dir.filePath("sub/b.txt")), dir.filePath("b.txt"));
        QCOMPARE(QFileInfo(dir.filePath("sub/b.txt")).readSymLink(), QString("../b.txt"));
    }

    void createRenameAndCopyText()
    {
        QTemporaryDir dir;
        write(dir.filePath("photo.tar.gz"), "x");

        TiroirWindowFixture f(dir.path(), dir.path(), QStringLiteral("trio"), QSize(1200, 640), 1);
        QVERIFY(f.ready);
        QMetaObject::invokeMethod(f.pane, "focusView");
        QTRY_VERIFY(f.pane->property("keys").toBool());
        FolderModel *m = f.backend->folder();
        auto *ops = f.pane->property("paneFileOps").value<FileOps *>();
        QVERIFY(ops);
        const auto field = [&]() -> QQuickItem * {
            QQuickItem *item = f.window->activeFocusItem();
            return item && item->property("cursorPosition").isValid() ? item : nullptr;
        };

        // a makes a file, or a folder when the name ends with /.
        typeText(f.window, "a");
        QTRY_VERIFY(field());
        typeText(f.window, "notes.md");
        QTest::keyClick(f.window, Qt::Key_Return);
        QTRY_VERIFY(QFileInfo(dir.filePath("notes.md")).isFile());
        QTRY_VERIFY(f.pane->property("keys").toBool());
        typeText(f.window, "a");
        QTRY_VERIFY(field());
        typeText(f.window, "drafts/");
        QTest::keyClick(f.window, Qt::Key_Return);
        QTRY_VERIFY(QFileInfo(dir.filePath("drafts")).isDir());
        QTRY_COMPARE(m->count(), 3);
        // Undone like any new file.
        QCOMPARE(ops->undoName(), QString("Undo New Folder"));

        // r puts the cursor before the extension, a long one included.
        QTRY_VERIFY(f.pane->property("keys").toBool());
        QMetaObject::invokeMethod(f.backend, "selectRequested", Q_ARG(QString, QStringLiteral("photo.tar.gz")));
        QTRY_COMPARE(f.pane->property("current").toMap().value("name").toString(), QString("photo.tar.gz"));
        typeText(f.window, "r");
        QTRY_VERIFY(field());
        QCOMPARE(field()->property("cursorPosition").toInt(), 5);
        QCOMPARE(field()->property("selectedText").toString(), QString());
        typeText(f.window, "-1");
        QTest::keyClick(f.window, Qt::Key_Return);
        QTRY_VERIFY(QFile::exists(dir.filePath("photo-1.tar.gz")));

        // c then a letter copies the path, the folder, the name or the
        // name without its extension, as text.
        QTRY_VERIFY(f.pane->property("keys").toBool());
        QMetaObject::invokeMethod(f.backend, "selectRequested", Q_ARG(QString, QStringLiteral("photo-1.tar.gz")));
        QTRY_COMPARE(f.pane->property("current").toMap().value("name").toString(), QString("photo-1.tar.gz"));
        typeText(f.window, "cc");
        QTRY_COMPARE(QGuiApplication::clipboard()->text(), dir.filePath("photo-1.tar.gz"));
        typeText(f.window, "cd");
        QTRY_COMPARE(QGuiApplication::clipboard()->text(), dir.path());
        typeText(f.window, "cf");
        QTRY_COMPARE(QGuiApplication::clipboard()->text(), QString("photo-1.tar.gz"));
        typeText(f.window, "cn");
        QTRY_COMPARE(QGuiApplication::clipboard()->text(), QString("photo-1"));
    }
};

QTEST_MAIN(KeysTests)
#include "test_keys.moc"
