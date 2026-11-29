import QtQuick

Item {
    id: wave
    required property var theme
    property var samples: []
    property bool horizontal: true
        Canvas {
            anchors.fill: parent
            anchors.leftMargin: wave.horizontal ? 19 : 9
            anchors.rightMargin: wave.horizontal ? 19 : 7
            anchors.topMargin: wave.horizontal ? 9 : 19
            anchors.bottomMargin: wave.horizontal ? 7 : 19
            property var values: wave.samples
            property color first: wave.theme.colors.accent
            property color second: wave.theme.colors.accent_alt || wave.theme.colors.accent
            property color third: wave.theme.colors.accent
            onValuesChanged: if (visible) requestPaint()
            onFirstChanged: requestPaint()
            onSecondChanged: requestPaint()
            onThirdChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const painter = getContext("2d");
                painter.clearRect(0, 0, width, height);
                if (values.length < 2 || width <= 0 || height <= 0)
                    return;
                const length = wave.horizontal ? width : height;
                const center = wave.horizontal ? height / 2 : width / 2;
                const reach = (wave.horizontal ? height : width) * 0.45;
                const gradient = painter.createLinearGradient(0, 0, wave.horizontal ? width : 0, wave.horizontal ? 0 : height);
                gradient.addColorStop(0, first);
                gradient.addColorStop(0.5, second);
                gradient.addColorStop(1, third);
                painter.strokeStyle = gradient;
                painter.lineWidth = 1.6;
                painter.beginPath();
                for (let index = 0; index < values.length; index++) {
                    const position = index * length / (values.length - 1);
                    const amplitude = Math.pow(Math.max(0, Math.min(1, values[index] / 100)), 0.65);
                    const offset = Math.sin(index * 1.35) * amplitude * reach;
                    if (wave.horizontal) {
                        if (index === 0) painter.moveTo(position, center + offset);
                        else painter.lineTo(position, center + offset);
                    } else {
                        if (index === 0) painter.moveTo(center + offset, position);
                        else painter.lineTo(center + offset, position);
                    }
                }
                painter.stroke();
            }
        }
}
