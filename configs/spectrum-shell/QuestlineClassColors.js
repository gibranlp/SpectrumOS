.pragma library

function forClass(name) {
    const key = String(name || "").toLowerCase().replace(/[^a-z]/g, "");
    return ({
        codewarlock: "#a855f7",
        taskpaladin: "#ff69b4",
        mindsage: "#06b6d4",
        systemsarchitect: "#3b82f6",
        timechronomancer: "#f97316",
        archaccountant: "#f59e0b"
    })[key] || "#94a3b8";
}
