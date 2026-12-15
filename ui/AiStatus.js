.pragma library

// Normalize C++ Native.LinuxTools QVariantList sequences (where Array.isArray is false) and JS arrays.
function normalizeAgents(data) {
    if (!data)
        return [];
    const rawAgents = data.agents;
    const nextAgents = [];
    if (rawAgents && typeof rawAgents === "object" && typeof rawAgents.length === "number") {
        for (let i = 0; i < rawAgents.length; i++) {
            const item = rawAgents[i];
            if (!item || !item.agent)
                continue;
            nextAgents.push({
                agent: String(item.agent),
                state: String(item.state || "working"),
                label: String(item.label || "Working…")
            });
        }
    }
    if (!nextAgents.length && data.active && data.agent) {
        nextAgents.push({
            agent: String(data.agent),
            state: String(data.state || "working"),
            label: String(data.label || "")
        });
    }
    return nextAgents;
}
