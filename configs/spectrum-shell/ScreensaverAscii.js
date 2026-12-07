.pragma library

const columns = 92;
const rows = 30;
const glyphs = "0123456789ABCDEF+-:=";
const frameSize = columns * rows;
const basePortrait = [
    "       /\\                                     /\\",
    "      /::\\__                           ____/::\\",
    "     /:..::::\\___      /\\_ /\\_    ___/::::..:\\",
    "    /:..../\\:::::\\____/::::::::\\__/::::/\\....:\\",
    "   /:... /  \\::::::::::::::::::::::::::/  \\...:\\",
    "   |:.. /::::\\::::::::::::::::::::::::/::::\\..:|",
    "   |:../:::::::::::::::::::::::::::::::::::::\\.:|",
    "   \\::::::::::::::::::::::::::::::::::::::::::::/",
    "    >:::::::::::::::::::::::::::::::::::::::::::<",
    "   /::::::::::::::::::::::::::::::::::::::::::::\\",
    "  /:::::::::::::::::::::::::::::::::::::::::::::\\",
    "  |::::::::::::::::::::::::::::::::::::::::::::::|",
    "--+----::::::::::::::::::v::::::::::::::::::----+--",
    "  |::----::::::::::::::\\_/ \\_/::::::::::::::----::|",
    "  \\:::::::::::::::::::::::::::::::::::::::::::::/",
    "    /~~~~~~\\_____________________________/~~~~~~\\",
    "   /  / /   \\                           /   \\ \\  \\",
    "  (___|_|____)_________________________ (____|_|___)"
];
const openEye = [": .--. :", ":/  * \\:", ":\\    /:", ": '--' :"];
const closedEye = ["        ", "        ", "  \\__/  ", "        "];
const eyePatch = [": .--. :", "-/####\\-", ":\\####/:", ": '--' :"];
const eyeRow = 8;
const eyeColumns = [12, 31];
const route = [
    { x: 6, y: 18, name: "[O] CAMPAIGN" },
    { x: 21, y: 11, name: "[O] SCROLLS" },
    { x: 35, y: 15, name: "[O] QUESTS" },
    { x: 48, y: 8, name: "[O] FOCUS" },
    { x: 62, y: 12, name: "[O] TREASURY" },
    { x: 75, y: 6, name: "[O] ARCHIVE" }
];
const cases = [
    {
        title: "IGOR_FIELD_NOTES // CASE 041",
        subject: "IGOR",
        detail: "CASE STATUS: PAW PRINTS CONFIRMED"
    },
    {
        title: "DETECTIVE IGOR // THE MISSING SCROLL",
        subject: "DETECTIVE IGOR",
        detail: "CASE STATUS: SCROLL RECOVERED",
        crown: [
            "______________",
            "__/              \\__",
            "/                     \\",
            "|.....................|",
            "_____/=======================\\________",
            "(______________________________________)"
        ],
        collar: [
            "\\======\\_________/======/",
            "\\      \\  /\\   /      /",
            "\\______\\/  \\_/______/"
        ]
    },
    {
        title: "STAR TROOPER // BEACON CHECK",
        subject: "STAR TROOPER",
        detail: "BEACON STATUS: SIGNAL ACQUIRED",
        crown: [
            "____________",
            "___/  _/\\_  _/\\_\\___",
            "/      [  ORBIT  ]     \\",
            "/______________________________\\",
            "/|                              |\\",
            "/ |__                          __| \\"
        ],
        collar: [
            "[=======]_________[=======]",
            "/ [::]       [++]       [::] \\",
            "/______________________________\\"
        ]
    },
    {
        title: "PIRATE IGOR // TREASURY MAP",
        subject: "PIRATE IGOR",
        detail: "TREASURY STATUS: MAP DECODED",
        eyePatch: true,
        crown: [
            "_________________",
            "/        _  _       \\",
            "/         (o)(o)        \\",
            "__   /           /__\\          \\   __",
            "\\ \\_/                           \\_/ /",
            "\\______=====================______/"
        ],
        collar: [
            "~~~~~~~~\\_________/~~~~~~~~",
            "\\       /==O",
            "\\_____/   O"
        ]
    },
    {
        title: "WIZARD IGOR // THE MIDNIGHT SPELL",
        subject: "WIZARD IGOR",
        detail: "GRIMOIRE STATUS: MOON RUNE FOUND",
        crown: [
            "/\\",
            "/++\\",
            "/  O   \\",
            "/  +     + \\",
            "___/______________\\___",
            "(____++++______++++____)"
        ],
        collar: [
            "\\........\\______/......../",
            "\\....    [<>]    ..../",
            "\\__________________/"
        ]
    },
    {
        title: "CHEF IGOR // THE MISSING BISCUIT",
        subject: "CHEF IGOR",
        detail: "KITCHEN STATUS: BISCUIT BATCH READY",
        crown: [
            "__---__",
            "__/        \\__",
            "/    (    )    \\",
            "\\__   |    |   __/",
            "|            |",
            "|============|"
        ],
        collar: [
            "\\___________/",
            "\\ [ MENU ] /",
            "|___[:::]___|"
        ]
    },
    {
        title: "AVIATOR IGOR // CLOUD WATCH",
        subject: "AVIATOR IGOR",
        detail: "FLIGHT STATUS: CLOUD BANK CLEARED",
        crown: [
            "___________",
            "___/           \\___",
            "/    __     __    \\",
            "/---( o )---( o )---\\",
            "|    '---'   '---'    |",
            "[__]                 [__]"
        ],
        collar: [
            "\\_________/=========",
            "\\=== FLIGHT ===\\\\",
            "\\_________/     \\\\"
        ]
    },
    {
        title: "JESTER IGOR // THE COURT JUBILEE",
        subject: "JESTER IGOR",
        detail: "COURT STATUS: ENCORE REQUESTED",
        crown: [
            "o               o",
            "/\\      o      /\\",
            "/  \\    /\\    /  \\",
            "/    \\__/  \\__/    \\",
            "\\       /\\       /",
            "\\=====\\/===== /"
        ],
        collar: [
            "\\__   __   __   __/",
            "\\_/  \\_/  \\_/  \\_/",
            "o    o    o    o"
        ]
    }
];
const transmissions = [
    "FIELD LOG    // IGOR FOUND THE MISSING SCROLL",
    "FOCUS TIMER  // THE NEXT QUEST CAN WAIT",
    "TREASURY     // PIRATE IGOR COUNTED THE COINS TWICE",
    "ARCHIVE      // STAR TROOPER BEACON RECEIVED"
];

function hash(seed) {
    const value = Math.imul(seed ^ (seed >>> 16), 0x45d9f3b);
    return (value >>> 0) / 4294967296;
}

function put(frame, x, y, glyph, tone) {
    if (x >= 0 && y >= 0 && x < columns && y < rows)
        frame[y * columns + x] = glyph.charCodeAt(0) + tone * 128;
}

function write(frame, x, y, text, tone) {
    for (let index = 0; index < text.length; ++index)
        if (text[index] !== " ") put(frame, x + index, y, text[index], tone);
}

function center(frame, y, text, tone) {
    const x = Math.floor((columns - text.length) / 2);
    frame.fill(0, y * columns + Math.max(0, x - 1), y * columns + Math.min(columns, x + text.length + 1));
    write(frame, x, y, text, tone);
}

function segment(frame, x1, y1, x2, y2, glyph, tone) {
    const count = Math.max(Math.abs(x2 - x1), Math.abs(y2 - y1));
    for (let step = 0; step <= count; ++step) {
        const progress = count ? step / count : 0;
        put(frame, Math.round(x1 + (x2 - x1) * progress),
            Math.round(y1 + (y2 - y1) * progress), glyph, tone);
    }
}

function specks(frame, tick) {
    for (let index = 1; index <= 84; ++index) {
        const x = Math.floor(hash(index * 71) * columns);
        const y = 4 + Math.floor(hash(index * 137) * 22);
        const blink = (tick + index * 17) % 47;
        put(frame, x, y, blink < 3 ? "+" : ".", blink < 3 ? 1 : 0);
    }
}

function igor(frame, elapsed, cycle) {
    const time = elapsed % 22;
    const tick = Math.floor(time * 20);
    specks(frame, tick);
    center(frame, 2, "[ SPECTRUM / QUESTLINE ]", 1);
    const caseFile = cases[cycle % cases.length];
    center(frame, 4, caseFile.title, 2);

    const portraitWidth = 52;
    const originX = Math.floor((columns - portraitWidth) / 2);
    const originY = 7;
    const blink = (time > 8.5 && time < 8.72) || (time > 13 && time < 13.22) || (time > 18 && time < 18.22);
    const eyes = blink ? closedEye : openEye;
    const scanRow = Math.floor((time - 5) * 5) % (basePortrait.length + 4);
    for (let y = 0; y < basePortrait.length; ++y) {
        const costume = caseFile.crown?.[y] ?? caseFile.collar?.[y - 15];
        const line = costume === undefined ? basePortrait[y] : costume.padStart(
            costume.length + Math.floor((portraitWidth - costume.length) / 2));
        for (let x = 0; x < line.length; ++x) {
            let glyph = line[x];
            let tone = glyph === ":" || glyph === "." ? 0 : glyph === "v" ? 2 : 1;
            if (y >= eyeRow && y < eyeRow + eyes.length) {
                const eyeX = eyeColumns.find(left => x >= left && x < left + eyes[0].length);
                if (eyeX !== undefined) {
                    const eye = caseFile.eyePatch && eyeX === eyeColumns[1] ? eyePatch : eyes;
                    const eyeGlyph = eye[y - eyeRow][x - eyeX];
                    glyph = blink && eyeGlyph === " " ? glyph : eyeGlyph;
                    tone = glyph === "*" ? 3 : glyph === ":" ? 0 : 2;
                    if (glyph === " " && !blink)
                        put(frame, originX + x, originY + y, glyph, tone);
                }
            }
            if (glyph === " ") continue;
            const threshold = 0.32 + y * 0.13 + hash(x + y * 119) * 1.83;
            const fadeAt = 20.2 + hash(x * 17 + y * 61) * 1.5;
            if (time < threshold || time > fadeAt) {
                if (hash(x * 7 + y * 43 + tick * 193) < 0.72) continue;
                glyph = glyphs[Math.floor(hash(x + y * 119 + tick * 27) * glyphs.length)];
                tone = 2;
            } else if (time > 5 && time < 8.8 && y === scanRow) {
                tone = 3;
            }
            put(frame, originX + x, originY + y, glyph, tone);
        }
    }

    const filled = Math.min(24, Math.floor(time * 5));
    center(frame, 26, time < 5 ? "RECONSTRUCTING [" + "#".repeat(filled) + ".".repeat(24 - filled) + "]"
        : time < 20 ? "PORTRAIT VERIFIED  //  SUBJECT: " + caseFile.subject : "SIGNAL FADING ...", 2);
    center(frame, 28, time < 5 ? "RECEIVING PORTRAIT FRAGMENTS" : caseFile.detail, 0);
}

function atlas(frame, elapsed, cycle) {
    const time = elapsed % 25;
    const tick = Math.floor(time * 20);
    specks(frame, tick);
    center(frame, 2, "[ SPECTRUM / QUESTLINE ATLAS ]", 1);
    segment(frame, 0, 21, columns - 1, 21, "-", 0);
    for (let end = -34; end <= columns + 36; end += 13)
        segment(frame, 45 + Math.round((end - 45) / 7), 21, end, rows - 1, end < 45 ? "/" : "\\", 0);
    for (let band = 0; band < 5; ++band) {
        const progress = (time * 0.36 + band / 5) % 1;
        const y = 22 + Math.floor(progress * progress * 7);
        for (let x = 0; x < columns; ++x)
            if ((x + 1) % 6 === 0) put(frame, x, y, "-", 0);
    }
    const current = Math.min(route.length - 1, Math.floor(time / 3.4));
    for (let index = 1; index < route.length; ++index) {
        const from = route[index - 1];
        const to = route[index];
        segment(frame, from.x + 2, from.y, to.x + 1, to.y, ".", index <= current ? 1 : 0);
    }
    if (current < route.length - 1) {
        const from = route[current];
        const to = route[current + 1];
        const progress = time / 3.4 - current;
        put(frame, Math.round(from.x + 2 + (to.x - from.x) * progress),
            Math.round(from.y + (to.y - from.y) * progress), "*", 3);
    }
    for (let index = 0; index < route.length; ++index) {
        const node = route[index];
        const name = index === current ? node.name.replace("[O]", "[*]") : node.name;
        frame.fill(0, node.y * columns + node.x, node.y * columns + node.x + name.length);
        write(frame, node.x, node.y, name, index === current ? 3 : index < current ? 1 : 2);
    }
    const message = transmissions[cycle % transmissions.length];
    const length = Math.min(message.length, Math.max(0, Math.floor((time - 1) * 16)));
    frame.fill(0, 24 * columns, 27 * columns);
    center(frame, 24, message.slice(0, length) + (tick % 16 < 8 ? "_" : ""), 2);
    center(frame, 26, "[ " + (time < 20.4 ? "TRACING ROUTE" : "ROUTE ARCHIVED") + " ]", 1);
}

function render(effect, elapsed) {
    const frame = new Uint16Array(frameSize);
    if (effect === "igor") igor(frame, elapsed, Math.floor(elapsed / 22));
    else atlas(frame, elapsed, Math.floor(elapsed / 25));

    const planes = [[], [], [], []];
    for (let y = 0; y < rows; ++y) {
        const line = ["", "", "", ""];
        for (let x = 0; x < columns; ++x) {
            const cell = frame[y * columns + x];
            const tone = cell >> 7;
            for (let plane = 0; plane < planes.length; ++plane)
                line[plane] += plane === tone && cell ? String.fromCharCode(cell & 127) : " ";
        }
        for (let plane = 0; plane < planes.length; ++plane) planes[plane].push(line[plane]);
    }
    return planes.map(lines => lines.join("\n"));
}
