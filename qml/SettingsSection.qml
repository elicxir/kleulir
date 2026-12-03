import QtQuick
import QtQuick.Layouts
import Kleulir

// One part of the settings page: its heading, then what goes inside, in a column.
ColumnLayout {
    id: root
    property string title: ""

    spacing: 10

    Heading {
        text: root.title
    }
}
