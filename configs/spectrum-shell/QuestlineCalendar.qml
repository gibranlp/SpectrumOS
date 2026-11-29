pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: calendar
    required property var theme
    property var questline: ({available: false})
    property bool loaded: false
    property var appointments: []
    property var evolution: null
    property bool sourcesExpanded: false
    signal eventRequested(var event)
    signal evolutionRequested()
    property date today: new Date()
    property date month: new Date(today.getFullYear(), today.getMonth(), 1)
    property string selectedDate: dateKey(today)
    readonly property int offset: (month.getDay() + 6) % 7
    readonly property int daysInMonth: new Date(month.getFullYear(), month.getMonth() + 1, 0).getDate()
    readonly property var entries: dueEntries().concat(appointmentEntries()).sort((a,b) =>
        a.date.localeCompare(b.date) || (a.kind === "event" ? a.all_day ? 0 : 1 : 2) - (b.kind === "event" ? b.all_day ? 0 : 1 : 2)
        || (a.start || "").localeCompare(b.start || "") || a.title.localeCompare(b.title))
    readonly property var selectedEntries: entries.filter(item => item.date === selectedDate)
    signal itemRequested(string taskId, string stepId)
    spacing: 12

    function dateKey(value): string { return Qt.formatDate(value, "yyyy-MM-dd"); }
    function validDate(value): bool {
        if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
        const parts = value.split("-").map(Number);
        return dateKey(new Date(parts[0], parts[1] - 1, parts[2], 12)) === value;
    }
    function dueEntries() {
        if (!questline.available) return [];
        const tasks = (questline.tasks || []).filter(task => !task.completed);
        const parents = new Map(tasks.map(task => [task.id, task]));
        const result = tasks.filter(task => validDate(task.due_date)).map(task => ({
            kind: "task", taskId: task.id, stepId: "", title: task.title, context: task.campaign || "Unfiled", date: task.due_date
        }));
        for (const step of questline.steps || []) {
            const parent = parents.get(step.parent_task_id);
            if (parent && !step.completed && validDate(step.due_date)) result.push({
                kind: "task", taskId: parent.id, stepId: step.id, title: step.title,
                context: (parent.campaign || "Unfiled") + " · " + parent.title, date: step.due_date
            });
        }
        return result.sort((a, b) => a.date.localeCompare(b.date) || a.title.localeCompare(b.title));
    }
    function appointmentEntries() {
        return appointments.filter(item => validDate(item.date) && item.uid && item.source_uid).map(item => Object.assign({},item,{kind:"event",title:item.title || qsTranslate("Spectrum", "Untitled appointment"),context:item.calendar || ""}));
    }
    function entryColor(item): color {
        return item.kind === "event" && /^#[0-9a-fA-F]{6}$/.test(item.color || "") ? item.color : dueColor(item.date);
    }
    function dayColors(key) {
        const items = entries.filter(item => item.date === key);
        const colors = [];
        if (items.some(item => item.kind !== "event")) colors.push(String(dueColor(key)));
        for (const item of items.filter(item => item.kind === "event")) {
            const color = String(entryColor(item));
            if (!colors.includes(color)) colors.push(color);
        }
        return colors.slice(0,3);
    }
    function eventTime(item): string {
        return item.all_day ? qsTranslate("Spectrum", "All day") : item.start_text === item.end_text ? item.start_text : item.start_text + "–" + item.end_text;
    }
    function urgency(value): string {
        const parts = value.split("-").map(Number);
        const days = (Date.UTC(parts[0], parts[1] - 1, parts[2])
            - Date.UTC(today.getFullYear(), today.getMonth(), today.getDate())) / 86400000;
        return days <= 0 ? "due" : days <= 3 ? "soon" : "later";
    }
    function dueColor(value): color {
        const level = urgency(value);
        return level === "due" ? (theme.colors.error || "#ff8c9a") : level === "soon" ? (theme.colors.warning || "#e6bd57") : theme.colors.accent;
    }
    function showToday(): void {
        today = new Date();
        month = new Date(today.getFullYear(), today.getMonth(), 1);
        selectedDate = dateKey(today);
    }
    function changeMonth(delta): void {
        month = new Date(month.getFullYear(), month.getMonth() + delta, 1);
        selectedDate = dateKey(month);
    }
    onSelectedDateChanged: agenda.contentY = 0

    RowLayout {
        visible: calendar.evolution !== null
        Layout.fillWidth: true
        ShellButton {
            objectName: "calendar-sources-toggle"
            label: qsTranslate("Spectrum", "Calendars") + (calendar.sourcesExpanded ? " ▴" : " ▾")
            fontFamily: calendar.theme.fontFamily
            fontSize: calendar.theme.fontSize
            backgroundColor: calendar.theme.colors.surface_alt
            foregroundColor: calendar.theme.colors.foreground
            onClicked: calendar.sourcesExpanded = !calendar.sourcesExpanded
        }
        Item { Layout.fillWidth: true }
        ShellButton {
            objectName: "calendar-open-evolution"
            label: qsTranslate("Spectrum", "Open Evolution")
            fontFamily: calendar.theme.fontFamily
            fontSize: calendar.theme.fontSize
            backgroundColor: calendar.theme.colors.surface_alt
            foregroundColor: calendar.theme.colors.foreground
            onClicked: calendar.evolutionRequested()
        }
    }
    Flow {
        visible: calendar.sourcesExpanded && calendar.evolution !== null
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: calendar.evolution ? calendar.evolution.calendars : []
            ShellButton {
                required property var modelData
                objectName: "calendar-source-" + modelData.uid
                label: (modelData.selected ? "✓ " : "○ ") + modelData.name
                width: Math.min(implicitWidth,parent.width)
                fontFamily: calendar.theme.fontFamily
                fontSize: calendar.theme.fontSize - 1
                enabled: calendar.evolution && !calendar.evolution.busy
                backgroundColor: modelData.selected ? Qt.alpha(modelData.color,0.22) : calendar.theme.colors.surface_alt
                foregroundColor: calendar.theme.colors.foreground
                border.width: modelData.selected ? 1 : 0
                border.color: modelData.color
                Accessible.role: Accessible.CheckBox
                Accessible.checked: modelData.selected
                onClicked: calendar.evolution.select(modelData.uid,!modelData.selected)
            }
        }
    }
    Text {
        Layout.fillWidth: true
        visible: calendar.evolution !== null && text.length > 0
        text: !calendar.evolution ? "" : calendar.evolution.error || ((calendar.evolution.busy || !calendar.evolution.loaded) ? qsTranslate("Spectrum", "Loading appointments…")
            : !calendar.evolution.available ? qsTranslate("Spectrum", "Evolution calendars are unavailable. Questline deadlines are still shown.")
            : calendar.evolution.failures.length ? qsTranslate("Spectrum", "Some calendars could not be read. Open Evolution to check your accounts.")
            : calendar.evolution.limited ? qsTranslate("Spectrum", "Showing a limited agenda. Open Evolution for all appointments.")
            : !calendar.evolution.calendars.length ? qsTranslate("Spectrum", "Add a calendar in Evolution to show appointments here.") : "")
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: calendar.theme.colors.muted
        font { family:calendar.theme.fontFamily; pixelSize:calendar.theme.fontSize - 2 }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: monthContent.implicitHeight + 32
        radius: 18
        color: calendar.theme.colors.surface_alt
        ColumnLayout {
            id: monthContent
            anchors { fill: parent; margins: 16 }
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: Qt.formatDate(calendar.month, "MMMM yyyy")
                    color: calendar.theme.colors.foreground
                    font { family: calendar.theme.fontFamily; pixelSize: calendar.theme.fontSize + 3; bold: true }
                }
                ShellButton {
                    objectName: "calendar-today"
                    label: qsTranslate("Spectrum", "Today")
                    fontFamily: calendar.theme.fontFamily
                    fontSize: calendar.theme.fontSize - 1
                    backgroundColor: calendar.theme.colors.surface
                    foregroundColor: calendar.theme.colors.foreground
                    onClicked: calendar.showToday()
                }
                Repeater {
                    model: [-1, 1]
                    ShellButton {
                        required property int modelData
                        objectName: modelData < 0 ? "calendar-previous" : "calendar-next"
                        label: modelData < 0 ? "‹" : "›"
                        fontFamily: calendar.theme.fontFamily
                        fontSize: calendar.theme.fontSize + 2
                        backgroundColor: calendar.theme.colors.surface
                        foregroundColor: calendar.theme.colors.foreground
                        onClicked: calendar.changeMonth(modelData)
                    }
                }
            }
            GridLayout {
                Layout.fillWidth: true
                columns: 7
                rowSpacing: 5
                columnSpacing: 5
                Repeater {
                    model: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
                    Text {
                        required property string modelData
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: qsTranslate("Calendar", modelData)
                        color: calendar.theme.colors.muted
                        font { family: calendar.theme.fontFamily; pixelSize: calendar.theme.fontSize - 2 }
                    }
                }
                Repeater {
                    model: 42
                    Rectangle {
                        id: cell
                        required property int index
                        readonly property int day: index - calendar.offset + 1
                        readonly property bool valid: day > 0 && day <= calendar.daysInMonth
                        readonly property string key: valid ? calendar.dateKey(new Date(calendar.month.getFullYear(), calendar.month.getMonth(), day, 12)) : ""
                        readonly property int count: calendar.entries.filter(item => item.date === key).length
                        readonly property bool selected: valid && key === calendar.selectedDate
                        readonly property bool isToday: valid && key === calendar.dateKey(calendar.today)
                        readonly property var markerColors: calendar.dayColors(key)
                        readonly property color markerColor: markerColors.length ? markerColors[0] : calendar.theme.colors.accent
                        objectName: "calendar-day-" + key
                        Layout.fillWidth: true
                        implicitHeight: Math.max(40, calendar.theme.fontSize + 26)
                        radius: 9
                        color: selected ? Qt.alpha(markerColor, 0.3) : count ? Qt.alpha(markerColor, 0.12) : "transparent"
                        border.width: selected || isToday ? 1 : 0
                        border.color: selected ? markerColor : calendar.theme.colors.accent
                        Accessible.role: Accessible.Button
                        Accessible.name: key + (count ? ", " + count + " due" : "")
                        Accessible.onPressAction: if (valid) calendar.selectedDate = key
                        Text {
                            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 5 }
                            text: cell.valid ? String(cell.day) : ""
                            color: cell.count ? cell.markerColor : calendar.theme.colors.foreground
                            font { family: calendar.theme.fontFamily; pixelSize: calendar.theme.fontSize + 1; bold: cell.isToday || cell.count > 0 }
                        }
                        Row {
                            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 5 }
                            spacing: 3
                            Repeater {
                                model: cell.markerColors
                                Rectangle {
                                    required property string modelData
                                    width: 5
                                    height: 4
                                    radius: 2
                                    color: modelData
                                }
                            }
                        }
                        KeyboardAction {
                            anchors.fill: parent
                            enabled: cell.valid
                            cursorShape: Qt.PointingHandCursor
                            onActivated: calendar.selectedDate = cell.key
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 14
                Repeater {
                    model: [{label: qsTranslate("Spectrum", "Later"), color: calendar.theme.colors.accent},
                        {label: qsTranslate("Spectrum", "Within 3 days"), color: calendar.theme.colors.warning || "#e6bd57"},
                        {label: qsTranslate("Spectrum", "Today / overdue"), color: calendar.theme.colors.error || "#ff8c9a"}]
                    RowLayout {
                        required property var modelData
                        spacing: 5
                        Rectangle { width: 5; height: 5; radius: 3; color: modelData.color }
                        Text {
                            text: modelData.label
                            color: calendar.theme.colors.muted
                            font { family: calendar.theme.fontFamily; pixelSize: calendar.theme.fontSize - 3 }
                        }
                    }
                }
                Item { Layout.fillWidth: true }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        text: Qt.formatDate(new Date(Number(calendar.selectedDate.slice(0, 4)), Number(calendar.selectedDate.slice(5, 7)) - 1, Number(calendar.selectedDate.slice(8, 10)), 12), "dddd, d MMMM")
            + (calendar.selectedEntries.length ? " · " + calendar.selectedEntries.length + (calendar.evolution ? qsTranslate("Spectrum", " items") : qsTranslate("Spectrum", " due")) : "")
        color: calendar.theme.colors.foreground
        wrapMode: Text.WordWrap
        font { family: calendar.theme.fontFamily; pixelSize: calendar.theme.fontSize; bold: true }
    }
    Text {
        Layout.fillWidth: true
        visible: calendar.selectedEntries.length === 0
        text: calendar.evolution ? qsTranslate("Spectrum", "No appointments or deadlines on this day.") : !calendar.loaded ? qsTranslate("Spectrum", "Loading due dates…") : !calendar.questline.available
            ? (calendar.questline.error ? qsTranslate("Spectrum", "Could not load Questline due dates.") : qsTranslate("Spectrum", "Questline due dates are unavailable."))
            : calendar.evolution ? qsTranslate("Spectrum", "No appointments or deadlines on this day.") : qsTranslate("Spectrum", "No tasks or steps due on this day.")
        color: calendar.theme.colors.muted
        wrapMode: Text.WordWrap
        font { family: calendar.theme.fontFamily; pixelSize: calendar.theme.fontSize - 1 }
    }
    ListView {
        id: agenda
        objectName: "calendar-agenda"
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(contentHeight, 180)
        visible: count > 0
        clip: true
        spacing: 5
        boundsBehavior: Flickable.StopAtBounds
        model: calendar.selectedEntries
        delegate: Rectangle {
            required property var modelData
            width: agenda.width
            implicitHeight: agendaText.implicitHeight + 18
            radius: 10
            color: calendar.theme.colors.surface_alt
            RowLayout {
                anchors { fill: parent; margins: 9 }
                spacing: 10
                Rectangle { width: 4; Layout.fillHeight: true; radius: 2; color: calendar.entryColor(modelData) }
                ColumnLayout {
                    id: agendaText
                    Layout.fillWidth: true
                    spacing: 3
                    Text {
                        Layout.fillWidth: true
                        text: (modelData.kind === "event" ? qsTranslate("Spectrum", "Appointment · ") : modelData.stepId ? qsTranslate("Spectrum", "Step · ") : qsTranslate("Spectrum", "Task · ")) + modelData.title
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: calendar.theme.colors.foreground
                        font { family: calendar.theme.fontFamily; pixelSize: calendar.theme.fontSize; bold: true }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: modelData.kind === "event" ? [calendar.eventTime(modelData),modelData.calendar,modelData.location].filter(Boolean).join(" · ") : modelData.context
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: calendar.theme.colors.muted
                        font { family: calendar.theme.fontFamily; pixelSize: calendar.theme.fontSize - 2 }
                    }
                }
                Text { text: "›"; color: calendar.theme.colors.muted; font.pixelSize: calendar.theme.fontSize + 4 }
            }
            KeyboardAction {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onActivated: {
                    if (modelData.kind === "event") calendar.eventRequested(modelData);
                    else calendar.itemRequested(modelData.taskId, modelData.stepId);
                }
            }
        }
    }
}
