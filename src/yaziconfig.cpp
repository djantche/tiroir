#include "yaziconfig.h"

#include "pathwatch.h"

#include <QCoreApplication>
#include <QFile>
#include <QMimeDatabase>
#include <QQmlEngine>
#include <QRegularExpression>
#include <QStandardPaths>

#include <toml++/toml.hpp>

#include <string_view>

namespace {

// Where a problem is, as an editor and yazi say it: file:line: what.
QString errorAt(const QString &path, const toml::source_region &where, const QString &what) {
    return where.begin.line > 0 ? QStringLiteral("%1:%2: %3").arg(path).arg(where.begin.line).arg(what)
                                : QStringLiteral("%1: %2").arg(path, what);
}

bool parse(const QByteArray &source, const QString &path, toml::table *out, QString *error) {
    try {
        *out = toml::parse(std::string_view(source.constData(), size_t(source.size())), path.toStdString());
    } catch (const toml::parse_error &e) {
        *error = errorAt(path, e.source(), QString::fromUtf8(e.description().data(), qsizetype(e.description().size())));
        return false;
    }
    return true;
}

// The user's tables merged into the preset's, key by key, as yazi does: a
// table goes on merging, anything else replaces the preset's value.
void mergeInto(toml::table &base, const toml::table &over) {
    for (const auto &[key, value] : over) {
        toml::table *inner = base.get_as<toml::table>(key);
        if (inner && value.is_table())
            mergeInto(*inner, *value.as_table());
        else
            base.insert_or_assign(key, value);
    }
}

// A glob as yazi writes them: * and ? as usual, ** across folders, and
// {a,b} for either.
QString globToExpression(const QString &glob) {
    QString out;
    int braces = 0;
    for (qsizetype i = 0; i < glob.size(); ++i) {
        const QChar c = glob.at(i);
        if (c == '*' && i + 1 < glob.size() && glob.at(i + 1) == '*') {
            out += QStringLiteral(".*");
            ++i;
        } else if (c == '*') {
            out += QStringLiteral("[^/]*");
        } else if (c == '?') {
            out += QStringLiteral("[^/]");
        } else if (c == '{') {
            out += QStringLiteral("(?:");
            ++braces;
        } else if (c == '}' && braces > 0) {
            out += ')';
            --braces;
        } else if (c == ',' && braces > 0) {
            out += '|';
        } else {
            out += QRegularExpression::escape(QString(c));
        }
    }
    return '^' + out + '$';
}

bool globMatches(const QString &glob, const QString &text) {
    return QRegularExpression(globToExpression(glob)).match(text).hasMatch();
}

QStringList stringsOf(const toml::node *node) {
    QStringList list;
    if (!node)
        return list;
    if (const auto s = node->value<std::string>())
        list << QString::fromStdString(*s);
    else if (const toml::array *items = node->as_array())
        for (const toml::node &item : *items)
            if (const auto text = item.value<std::string>())
                list << QString::fromStdString(*text);
    return list;
}

}  // namespace

YaziConfig::YaziConfig(const QString &configDir, QObject *parent)
    : QObject(parent), m_path(configDir + "/yazi.toml") {
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, &YaziConfig::reload);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &YaziConfig::reload);
    reload();
}

YaziConfig *YaziConfig::instance() {
    static YaziConfig *shared = new YaziConfig(
        QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/tiroir", qApp);
    return shared;
}

void YaziConfig::registerQml() {
    qmlRegisterSingletonType<YaziConfig>("Tiroir", 1, 0, "YaziConfig", [](QQmlEngine *, QJSEngine *) -> QObject * {
        QQmlEngine::setObjectOwnership(instance(), QQmlEngine::CppOwnership);
        return instance();
    });
}

void YaziConfig::reload() {
    // An editor saves by replacing the file, so the watch is re-armed every
    // time, on the folder as well, so a yazi.toml made later is seen.
    armPathWatch(m_watcher, {m_path}, true);

    QString error;
    toml::table preset;
    QFile presetFile(QStringLiteral(":/yazi-default.toml"));
    if (!presetFile.open(QIODevice::ReadOnly) || !parse(presetFile.readAll(), presetFile.fileName(), &preset, &error))
        qFatal("tiroir: the built-in yazi.toml doesn't load: %s", qPrintable(error));
    const toml::table defaults = preset;

    // Kept apart as well: merging copies values without where they were.
    toml::table user;
    QFile userFile(m_path);
    if (userFile.exists()) {
        if (!userFile.open(QIODevice::ReadOnly))
            error = QStringLiteral("%1: %2").arg(m_path, userFile.errorString());
        else if (parse(userFile.readAll(), m_path, &user, &error))
            mergeInto(preset, user);
    }

    // Each setting read from the merged tables, falling back to the preset's
    // when the user's is of the wrong kind.
    const auto wrong = [&](const char *key, const toml::node *, const QString &what) {
        if (!error.isEmpty())
            return;
        const toml::node *mine = user.at_path(std::string("mgr.") + key).node();
        error = errorAt(m_path, mine ? mine->source() : toml::source_region{},
                        QStringLiteral("[mgr] %1 must be %2").arg(QLatin1String(key), what));
    };
    QVariantList ratio;
    if (const toml::node *node = preset.at_path("mgr.ratio").node()) {
        const toml::array *items = node->as_array();
        if (items && items->size() == 3) {
            for (const toml::node &item : *items)
                if (const auto n = item.value<int64_t>(); n && *n >= 0)
                    ratio << int(*n);
        }
        if (ratio.size() != 3) {
            wrong("ratio", node, QStringLiteral("three whole numbers, such as [1, 4, 3]"));
            ratio.clear();
            for (const toml::node &item : *defaults.at_path("mgr.ratio").as_array())
                ratio << int(item.value<int64_t>().value_or(0));
        }
    }
    QString linemode;
    if (const toml::node *node = preset.at_path("mgr.linemode").node()) {
        if (const auto s = node->value<std::string>())
            linemode = QString::fromStdString(*s);
        else
            wrong("linemode", node, QStringLiteral("a name, such as \"size\""));
    }
    if (linemode.isEmpty())
        linemode = QString::fromStdString(defaults.at_path("mgr.linemode").value_or(std::string("none")));
    int scrolloff = int(defaults.at_path("mgr.scrolloff").value_or(int64_t(0)));
    if (const toml::node *node = preset.at_path("mgr.scrolloff").node()) {
        if (const auto n = node->value<int64_t>(); n && *n >= 0)
            scrolloff = int(*n);
        else
            wrong("scrolloff", node, QStringLiteral("a whole number"));
    }

    // The user's own openers and the rules that use them, in yazi's order:
    // what they prepend, then their rules, then what they append.
    QVariantMap openers;
    if (const toml::table *table = user.get_as<toml::table>("opener"))
        for (const auto &[name, node] : *table) {
            QVariantList list;
            if (const toml::array *items = node.as_array())
                for (const toml::node &item : *items) {
                    const toml::table *one = item.as_table();
                    if (!one || !one->get("run"))
                        continue;
                    // Only what runs on Linux.
                    const QStringList platforms = stringsOf(one->get("for"));
                    if (!platforms.isEmpty() && !platforms.contains("linux") && !platforms.contains("unix"))
                        continue;
                    const auto text = [&](const char *key) {
                        return QString::fromStdString(one->get(key) ? one->get(key)->value_or(std::string()) : std::string());
                    };
                    list << QVariantMap{{"run", text("run")},
                                        {"desc", text("desc").isEmpty() ? text("run") : text("desc")},
                                        {"block", one->get(std::string_view("block")) && one->get(std::string_view("block"))->value_or(false)},
                                        {"orphan", one->get(std::string_view("orphan")) && one->get(std::string_view("orphan"))->value_or(false)}};
                }
            openers.insert(QString::fromUtf8(name.data(), qsizetype(name.length())), list);
        }
    QVariantList rules;
    if (const toml::table *table = user.get_as<toml::table>("open"))
        for (const char *key : {"prepend_rules", "rules", "append_rules"})
            if (const toml::array *items = table->get_as<toml::array>(key))
                for (const toml::node &item : *items)
                    if (const toml::table *rule = item.as_table()) {
                        const auto text = [&](const char *name) {
                            return QString::fromStdString(rule->get(name) ? rule->get(name)->value_or(std::string()) : std::string());
                        };
                        rules << QVariantMap{{"mime", text("mime")},
                                             {"url", text("url").isEmpty() ? text("name") : text("url")},
                                             {"use", stringsOf(rule->get("use"))}};
                    }
    m_rules = rules;
    m_openers = openers;

    if (!error.isEmpty() && error != m_error)
        qWarning("tiroir: yazi.toml: %s", qPrintable(error));
    if (ratio == m_ratio && linemode == m_linemode && scrolloff == m_scrolloff && error == m_error)
        return;
    m_ratio = ratio;
    m_linemode = linemode;
    m_scrolloff = scrolloff;
    m_error = error;
    emit changed();
}

QVariantList YaziConfig::openersFor(const QString &path) const {
    if (m_rules.isEmpty())
        return {};
    const QFileInfo info(path);
    const QString mime = info.isDir() ? QStringLiteral("inode/directory") : QMimeDatabase().mimeTypeForFile(path).name();
    for (const QVariant &item : m_rules) {
        const QVariantMap rule = item.toMap();
        const QString byMime = rule.value("mime").toString(), byName = rule.value("url").toString();
        // A rule's `url` is read against the whole path when it has a folder
        // in it, and the name alone otherwise, as one is usually written.
        const bool matches = (!byMime.isEmpty() && (globMatches(byMime, mime) || (info.isDir() && globMatches(byMime, QStringLiteral("folder/directory")))))
                             || (!byName.isEmpty() && globMatches(byName, byName.contains('/') ? path : info.fileName()));
        if (!matches)
            continue;
        QVariantList found;
        for (const QString &name : rule.value("use").toStringList())
            found << m_openers.value(name).toList();
        return found;
    }
    return {};
}
