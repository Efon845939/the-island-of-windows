.pragma library
// Explicit broadcast markers; ordinary titles such as "Live Forever" are not live signals.
function isLiveTitle(title) {
    const raw = String(title || "");
    const en = raw.toLowerCase();
    const tr = raw.replace(/\u0130/g, "i").replace(/I/g, "\u0131").toLowerCase();
    const reEn = /[([]\s*live\s*[)\]]|(?:^|[\s🔴•|/\\-])live\s*(?::|stream(?:ing)?)(?=$|[\s!?.:,\-|/)])/i;
    const reTr = /[([]\s*canl\u0131\s*[)\]]|(?:^|[\s🔴•|/\\-])canl\u0131\s*(?:yay\u0131n[\u0131ia]?|:)(?=$|[\s!?.:,\-|/)])/i;
    return reEn.test(en) || reTr.test(tr);
}
