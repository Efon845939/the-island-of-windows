import QtQml.Models

ListModel {
    enum Roles {
        IdRole = 257,
        CreatedRole = 258,
        ApplicationNameRole = 259,
        SummaryRole = 260,
        BodyRole = 261,
        ApplicationIconNameRole = 262,
        OriginNameRole = 263,
        DesktopEntryRole = 264,
        HasReplyActionRole = 265,
        ReplyPlaceholderTextRole = 266,
        ActionNamesRole = 267,
        ActionLabelsRole = 268,
        UrlsRole = 269,
        HintsRole = 270,
        ExpiredRole = 271,
        ClosableRole = 272
    }
    enum Options {
        GroupDisabled = 0,
        Close = 1
    }

    property bool showExpired: true
    property bool showDismissed: true
    property bool showNotifications: true
    property bool showJobs: false
    property bool showAddedDuringInhibition: true
    property int groupMode: 0
    property int limit: 100

    function data(idx, role) { return undefined; }
    function invokeAction(idx, key) {}
    function reply(idx, text, opts) {}
    function startTimeout(idx) {}
}
