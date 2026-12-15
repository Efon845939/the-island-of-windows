// SPDX-License-Identifier: GPL-3.0-or-later
.pragma library
function open(model, roles, notificationId, launch) {
    if (!notificationId || !model) return false;
    for (let row = 0; row < model.count; ++row) {
        const index = model.index(row, 0);
        if (String(model.data(index, roles.IdRole)) !== String(notificationId)) continue;
        if (model.data(index, roles.HasDefaultActionRole) === true) {
            model.invokeDefaultAction(index);
            return true;
        }
        let desktop = String(model.data(index, roles.DesktopEntryRole) || "");
        if (desktop && !desktop.endsWith(".desktop")) desktop += ".desktop";
        if (/^[A-Za-z0-9][A-Za-z0-9_.-]*\.desktop$/.test(desktop)) { launch(desktop); return true; }
        return false;
    }
    return false;
}
