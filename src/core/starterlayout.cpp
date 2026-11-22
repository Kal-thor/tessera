// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "starterlayout.h"

using namespace Qt::StringLiterals;

namespace Tessera {

namespace {
struct Slot {
    QStringList candidates;   // the first installed one is pinned
};
struct StarterGroup {
    QString title;
    int column;
    QStringList liveFeeds;    // wide live tiles first
    QList<Slot> apps;
};
const QList<StarterGroup> &plan()
{
    static const QList<StarterGroup> p{
        {u"Productivity"_s, 0, {u"tessera.clock"_s, u"tessera.weather"_s}, {
            {{u"org.kde.dolphin.desktop"_s, u"org.gnome.Nautilus.desktop"_s, u"thunar.desktop"_s, u"pcmanfm-qt.desktop"_s, u"nemo.desktop"_s}},
            {{u"org.kde.kate.desktop"_s, u"org.kde.kwrite.desktop"_s, u"org.gnome.TextEditor.desktop"_s, u"org.gnome.gedit.desktop"_s, u"code.desktop"_s}},
            {{u"libreoffice-writer.desktop"_s, u"libreoffice-startcenter.desktop"_s, u"onlyoffice-desktopeditors.desktop"_s, u"org.kde.calligrawords.desktop"_s}},
            {{u"org.kde.okular.desktop"_s, u"org.gnome.Evince.desktop"_s, u"org.gnome.Papers.desktop"_s}},
            {{u"org.kde.kcalc.desktop"_s, u"org.kde.kalk.desktop"_s, u"org.gnome.Calculator.desktop"_s, u"qalculate-gtk.desktop"_s}},
            {{u"org.kde.konsole.desktop"_s, u"org.gnome.Console.desktop"_s, u"org.gnome.Terminal.desktop"_s, u"Alacritty.desktop"_s, u"kitty.desktop"_s}},
            {{u"systemsettings.desktop"_s, u"org.kde.systemsettings.desktop"_s, u"org.gnome.Settings.desktop"_s}},
        }},
        {u"Web"_s, 1, {}, {
            {{u"firefox.desktop"_s, u"org.mozilla.firefox.desktop"_s, u"chromium.desktop"_s, u"google-chrome.desktop"_s, u"brave-browser.desktop"_s,
              u"vivaldi-stable.desktop"_s, u"librewolf.desktop"_s, u"zen.desktop"_s, u"org.kde.falkon.desktop"_s, u"microsoft-edge.desktop"_s}},
            {{u"org.mozilla.Thunderbird.desktop"_s, u"thunderbird.desktop"_s, u"org.kde.kmail2.desktop"_s, u"org.gnome.Geary.desktop"_s, u"evolution.desktop"_s}},
            {{u"discord.desktop"_s, u"com.discordapp.Discord.desktop"_s, u"org.telegram.desktop.desktop"_s, u"signal-desktop.desktop"_s,
              u"element-desktop.desktop"_s, u"slack.desktop"_s, u"org.kde.neochat.desktop"_s}},
        }},
        {u"Media"_s, 1, {u"tessera.media"_s}, {
            {{u"org.kde.elisa.desktop"_s, u"spotify.desktop"_s, u"com.spotify.Client.desktop"_s, u"strawberry.desktop"_s, u"org.gnome.Music.desktop"_s, u"rhythmbox.desktop"_s}},
            {{u"org.kde.haruna.desktop"_s, u"vlc.desktop"_s, u"mpv.desktop"_s, u"org.kde.dragonplayer.desktop"_s, u"io.github.celluloid_player.Celluloid.desktop"_s, u"org.gnome.Totem.desktop"_s}},
            {{u"org.kde.gwenview.desktop"_s, u"org.gnome.Loupe.desktop"_s, u"org.gnome.eog.desktop"_s, u"ristretto.desktop"_s}},
            {{u"org.kde.discover.desktop"_s, u"org.gnome.Software.desktop"_s}},
        }},
    };
    return p;
}
}

LayoutDocument starterLayout(const std::function<bool(const QString &)> &installed)
{
    LayoutDocument d;
    for (const StarterGroup &sg : plan()) {
        Group g;
        g.id = LayoutDocument::newId();
        g.title = sg.title;
        g.column = sg.column;
        d.groups.append(g);
        // the media tile is medium; clock and weather are wide
        for (const QString &feed : sg.liveFeeds) d.pinLive(feed, feed == u"tessera.media" ? TileSize::Medium : TileSize::Wide);
        for (const Slot &s : sg.apps) {
            for (const QString &id : s.candidates) {
                if (installed(id)) {
                    d.pinApp(id);
                    break;
                }
            }
        }
    }
    d.pruneEmpty();   // a group with nothing installed goes away
    return d;
}
}
