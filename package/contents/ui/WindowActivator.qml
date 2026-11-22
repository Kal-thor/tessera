// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.taskmanager as TaskManager

// Brings an app's window forward (e.g. the player the media tile shows). Uses Plasma's task
// manager model; loaded through a Loader, so without it Tessera simply starts the app instead.
Item {
    id: activator
    TaskManager.TasksModel {
        id: tasks
        groupMode: TaskManager.TasksModel.GroupDisabled
        filterByVirtualDesktop: false
        filterByActivity: false
        filterByScreen: false
        filterMinimized: false
    }
    function norm(id) { return String(id || "").toLowerCase().replace(/\.desktop$/, "") }
    // true when a window of appId was found and asked to activate (minimized ones are restored)
    function activate(appId) {
        const want = norm(appId)
        if (!want) return false
        for (let i = 0; i < tasks.count; ++i) {
            const index = tasks.index(i, 0)
            if (!tasks.data(index, TaskManager.AbstractTasksModel.IsWindow)) continue
            const id = norm(tasks.data(index, TaskManager.AbstractTasksModel.AppId))
            if (id === want || id.endsWith("." + want) || want.endsWith("." + id)) {
                tasks.requestActivate(index)
                return true
            }
        }
        return false
    }
}
