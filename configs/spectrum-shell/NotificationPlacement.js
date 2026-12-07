.pragma library

function place(screenWidth, screenHeight, width, top, bottom, obstacles, gap, minimumHeight) {
    const right = screenWidth - width;
    const columns = [right];
    for (const rect of obstacles)
        columns.push(rect.x - width - gap);
    for (const x of columns) {
        if (x < 8 || x > right) continue;
        let y = top;
        const blockers = obstacles.filter(rect => rect.width > 0 && rect.height > 0
            && x < rect.x + rect.width + gap && x + width > rect.x - gap)
            .sort((a, b) => a.y - b.y);
        for (const rect of blockers) {
            if (rect.y + rect.height + gap <= y) continue;
            if (rect.y - gap - y >= minimumHeight)
                return {right: right - x, top: y, height: rect.y - gap - y};
            y = Math.max(y, rect.y + rect.height + gap);
        }
        if (screenHeight - bottom - y >= minimumHeight)
            return {right: right - x, top: y, height: screenHeight - bottom - y};
    }
    return {right: 0, top: top, height: 0};
}
