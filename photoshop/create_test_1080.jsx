// Create_TEST_1080.jsx — 1080x1080 black canvas + centered gold "TEST" title
// Run: Photoshop > File > Scripts > Browse... (or drag onto Photoshop)
#target photoshop
app.bringToFront();

(function () {
    // ---------- CONFIG ----------
    var W = 1080, H = 1080, RES = 72;
    var TITLE = "TEST";
    var FONT_SIZE = 240;                                   // px
    var FONT_CANDIDATES = ["Montserrat-ExtraBold", "Montserrat-Bold", "Futura-Bold", "Arial-BoldMT", "ArialMT"];
    var GOLD_FLAT = "D4AF37";                              // fallback flat gold
    var GOLD_STOPS = [                                     // [R,G,B, location 0-4096]
        [138, 106, 31, 0],
        [245, 215, 122, 1300],
        [255, 243, 196, 2048],
        [212, 175, 55, 2800],
        [122, 90, 22, 4096]
    ];

    // ---------- SAVE PREFS ----------
    var oRuler = app.preferences.rulerUnits, oType = app.preferences.typeUnits, oBg = app.backgroundColor;
    app.preferences.rulerUnits = Units.PIXELS;
    app.preferences.typeUnits = TypeUnits.PIXELS;

    try {
        // ---------- DOCUMENT (black background) ----------
        var black = new SolidColor(); black.rgb.hexValue = "000000";
        app.backgroundColor = black;
        var doc = app.documents.add(W, H, RES, "TEST_1080x1080", NewDocumentMode.RGB, DocumentFill.BACKGROUNDCOLOR);

        // ---------- TEXT LAYER ----------
        var lyr = doc.artLayers.add();
        lyr.kind = LayerKind.TEXT;
        lyr.name = "Title — TEST";
        var ti = lyr.textItem;
        ti.contents = TITLE;
        ti.font = pickFont(FONT_CANDIDATES);
        ti.size = new UnitValue(FONT_SIZE, "px");
        ti.tracking = 40;
        ti.justification = Justification.CENTER;
        var gold = new SolidColor(); gold.rgb.hexValue = GOLD_FLAT;
        ti.color = gold;
        ti.position = [W / 2, H / 2];

        // ---------- TRUE OPTICAL CENTER (by pixel bounds) ----------
        var b = lyr.bounds;
        var cx = (b[0].as("px") + b[2].as("px")) / 2;
        var cy = (b[1].as("px") + b[3].as("px")) / 2;
        lyr.translate(W / 2 - cx, H / 2 - cy);

        // ---------- METALLIC GOLD GRADIENT OVERLAY ----------
        try { applyGoldGradient(GOLD_STOPS); } catch (e) { /* keeps flat gold */ }

    } catch (err) {
        alert("Script error: " + err.message + " (line " + err.line + ")");
    } finally {
        app.preferences.rulerUnits = oRuler;
        app.preferences.typeUnits = oType;
        app.backgroundColor = oBg;
    }

    // ---------- HELPERS ----------
    function pickFont(list) {
        for (var i = 0; i < list.length; i++) {
            try { app.fonts.getByName(list[i]); return list[i]; } catch (e) {}
        }
        return "ArialMT";
    }

    function c2t(s) { return charIDToTypeID(s); }

    function applyGoldGradient(stops) {
        var d = new ActionDescriptor(), r = new ActionReference();
        r.putProperty(c2t("Prpr"), c2t("Lefx"));
        r.putEnumerated(c2t("Lyr "), c2t("Ordn"), c2t("Trgt"));
        d.putReference(c2t("null"), r);

        var fx = new ActionDescriptor();
        fx.putUnitDouble(c2t("Scl "), c2t("#Prc"), 100);

        var gf = new ActionDescriptor();
        gf.putBoolean(c2t("enab"), true);
        gf.putEnumerated(c2t("Md  "), c2t("BlnM"), c2t("Nrml"));
        gf.putUnitDouble(c2t("Opct"), c2t("#Prc"), 100);

        var g = new ActionDescriptor();
        g.putString(c2t("Nm  "), "Metallic Gold");
        g.putEnumerated(c2t("GrdF"), c2t("GrdF"), c2t("CstS"));
        g.putDouble(c2t("Intr"), 4096);

        var cl = new ActionList();
        for (var i = 0; i < stops.length; i++) {
            var s = new ActionDescriptor(), c = new ActionDescriptor();
            c.putDouble(c2t("Rd  "), stops[i][0]);
            c.putDouble(c2t("Grn "), stops[i][1]);
            c.putDouble(c2t("Bl  "), stops[i][2]);
            s.putObject(c2t("Clr "), c2t("RGBC"), c);
            s.putEnumerated(c2t("Type"), c2t("Clry"), c2t("UsrS"));
            s.putInteger(c2t("Lctn"), stops[i][3]);
            s.putInteger(c2t("Mdpn"), 50);
            cl.putObject(c2t("Clrt"), s);
        }
        g.putList(c2t("Clrs"), cl);

        var tl = new ActionList();
        var locs = [0, 4096];
        for (var j = 0; j < 2; j++) {
            var t = new ActionDescriptor();
            t.putUnitDouble(c2t("Opct"), c2t("#Prc"), 100);
            t.putInteger(c2t("Lctn"), locs[j]);
            t.putInteger(c2t("Mdpn"), 50);
            tl.putObject(c2t("TrnS"), t);
        }
        g.putList(c2t("Trns"), tl);

        gf.putObject(c2t("Grad"), c2t("Grdn"), g);
        gf.putUnitDouble(c2t("Angl"), c2t("#Ang"), 90);
        gf.putEnumerated(c2t("Type"), c2t("GrdT"), c2t("Lnr "));
        gf.putBoolean(c2t("Rvrs"), false);
        gf.putBoolean(c2t("Algn"), true);
        gf.putUnitDouble(c2t("Scl "), c2t("#Prc"), 100);

        fx.putObject(c2t("GrFl"), c2t("GrFl"), gf);
        d.putObject(c2t("T   "), c2t("Lefx"), fx);
        executeAction(c2t("setd"), d, DialogModes.NO);
    }
})();
