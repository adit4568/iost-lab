class StProbe {
    init() {}
    can_update(d) { return true }

    rt() {
        let out = [];
        let vals = ["abc", "", "a".repeat(60000), "{\"a\":1,\"b\":[1,2,3]}", "\u00e9\u0000\u007f", "0x" + "f".repeat(100)];
        for (let i = 0; i < vals.length; i++) { storage.put("k" + i, vals[i]); }
        for (let i = 0; i < vals.length; i++) {
            let g = storage.get("k" + i);
            out.push((typeof g === "string" && g === vals[i]) ? "1" : ("X" + i + ":" + typeof g + ":" + ("" + g).length));
        }
        return out.join(",");
    }

    mp() {
        let key = "m".repeat(64);
        let fields = ["a b", "x.y", "q\"z", "A B C", "~!$%^&*()_+", "A".repeat(64)];
        for (let i = 0; i < fields.length; i++) { storage.mapPut(key, fields[i], "v" + i); }
        let ks = storage.mapKeys(key);
        let r = ["n" + ks.length];
        for (let i = 0; i < fields.length; i++) {
            let g = storage.mapGet(key, fields[i]);
            r.push(g === "v" + i ? "1" : ("X" + i + ":" + g));
        }
        storage.mapDel(key, fields[0]);
        r.push("d" + storage.mapKeys(key).length);
        r.push("len" + storage.mapLen(key));
        return r.join(",");
    }

    badkey() { storage.put("a@b", "1"); return "noerror"; }

    bigkey() { storage.put("k".repeat(65), "1"); return "noerror"; }

    badmapkey() { storage.mapPut("a-b", "f", "1"); return "noerror"; }
}
module.exports = StProbe;
