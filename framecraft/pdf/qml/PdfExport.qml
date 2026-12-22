import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import Framecraft
// Save a copy in another shape: smaller, searchable, locked, as pictures, as text, as a Word file
Sheet {
    id: ex
    required property var view
    readonly property var doc: view.doc
    property string kind: "pdf"
    property string pages: "all"        // all, this, some
    property var only: []
    property string folder: ""
    wide: 640
    title: "Save a copy"
    readonly property var kinds: [
        { k: "pdf", t: "PDF", d: "The same, as a new file", ext: ".pdf", suffix: " (copy)" },
        { k: "smaller", t: "Smaller PDF", d: "Pictures squeezed, for email", ext: ".pdf", suffix: " (smaller)" },
        { k: "ocr", t: "Searchable PDF", d: "Scanned pages get words you can find and copy", ext: ".pdf", suffix: " (searchable)" },
        { k: "pdfa", t: "PDF/A", d: "For keeping for years", ext: ".pdf", suffix: " (archive)" },
        { k: "png", t: "Pictures (PNG)", d: "One picture per page, sharp", ext: ".png", suffix: "" },
        { k: "jpg", t: "Pictures (JPG)", d: "One picture per page, small", ext: ".jpg", suffix: "" },
        { k: "docx", t: "Word", d: "Words and pictures, the layout roughly", ext: ".docx", suffix: "" },
        { k: "markdown", t: "Markdown", d: "Words with headings and lists", ext: ".md", suffix: "" },
        { k: "text", t: "Plain text", d: "Just the words", ext: ".txt", suffix: "" },
        { k: "html", t: "Web page", d: "Opens in a browser", ext: ".html", suffix: "" },
        { k: "svg", t: "Drawings (SVG)", d: "One drawing per page, for design apps", ext: ".svg", suffix: "" } ]
    readonly property var now: kinds.find(c => c.k === kind) || kinds[0]
    readonly property bool isPdf: now.ext === ".pdf"
    readonly property string base: doc.name.replace(/\.pdf$/i, "")

    function show(k) {
        kind = k || "pdf"; pages = only.length ? "some" : "all"; folder = Sys.canWrite(doc.path.slice(0, doc.path.lastIndexOf("/"))) ? doc.path.slice(0, doc.path.lastIndexOf("/")) : Sys.home + "/Documents";
        pw.text = ""; lockMarks.on = false; name.text = base + (only.length ? " (pages)" : (kinds.find(c => c.k === kind) || kinds[0]).suffix); open();
    }
    onKindChanged: if (visible) name.text = base + (only.length ? " (pages)" : (kinds.find(c => c.k === kind) || kinds[0]).suffix)
    onClosed: only = []
    function list() { return pages === "this" ? [view.cur] : pages === "some" ? (only.length ? only : parse(range.text)) : []; }
    function parse(t) { const out = []; for (const part of t.split(",")) { const m = part.trim().match(/^(\d+)\s*(?:-\s*(\d+))?$/); if (!m) continue; const a = +m[1], b = m[2] ? +m[2] : a; for (let i = Math.min(a, b); i <= Math.max(a, b) && i <= doc.pages; ++i) if (i >= 1 && !out.includes(i - 1)) out.push(i - 1); } return out.sort((a, b) => a - b); }
    function go() {
        const to = doc.freeName(folder, name.text.trim() || base, now.ext);
        if (pages === "some" && !list().length) { view.toast("Which pages? For example 1-3, 6", true); return; }
        doc.exportTo(to, kind, { pages: list(), password: kind === "pdf" || kind === "smaller" ? pw.text : "", bake: lockMarks.on, dpi: dpi.value, language: lang.value });
        close();
    }

    Grid {
        columns: 2; spacing: 8; width: parent.width
        Repeater { model: ex.kinds
            Rectangle { required property var modelData; width: (ex.availableWidth - 8) / 2; height: 54; radius: Theme.r(14)
                color: ex.kind === modelData.k ? Theme.accent : km.containsMouse ? Theme.cardHi : Theme.card
                Column { anchors { left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    Txt { width: parent.width; text: modelData.t; weight: 640; color: ex.kind === modelData.k ? Theme.inkAccent : Theme.text }
                    Txt { width: parent.width; text: modelData.d; font.pixelSize: 11; color: ex.kind === modelData.k ? Theme.inkAccent : Theme.dim } }
                MouseArea { id: km; anchors.fill: parent; hoverEnabled: true; onClicked: ex.kind = parent.modelData.k } } }
    }
    Row { spacing: 8; visible: ex.only.length === 0
        Txt { height: 34; width: 70; text: "Pages"; color: Theme.dim }
        Btn { implicitHeight: 34; label: "All"; on: ex.pages === "all"; onClicked: ex.pages = "all" }
        Btn { implicitHeight: 34; label: "This one (" + (ex.view.cur + 1) + ")"; on: ex.pages === "this"; onClicked: ex.pages = "this" }
        Btn { implicitHeight: 34; label: "Some"; on: ex.pages === "some"; onClicked: { ex.pages = "some"; range.input.forceActiveFocus(); } }
        Field { id: range; visible: ex.pages === "some"; width: 140; implicitHeight: 34; hint: "1-3, 6" }
    }
    Txt { visible: ex.only.length > 0; height: 34; color: Theme.dim; text: ex.only.length === 1 ? "Page " + (ex.only[0] + 1) : ex.only.length + " pages" }
    Row { spacing: 8; visible: ex.kind === "png" || ex.kind === "jpg"
        Txt { height: 34; width: 70; text: "Sharpness"; color: Theme.dim }
        Repeater { id: dpi; property int value: 150; model: [{ v: 72, t: "Screen" }, { v: 150, t: "Good" }, { v: 300, t: "Print" }]
            Btn { required property var modelData; implicitHeight: 34; label: modelData.t; on: dpi.value === modelData.v; onClicked: dpi.value = modelData.v } }
    }
    Row { spacing: 8; visible: ex.kind === "ocr"
        Txt { height: 34; width: 70; text: "Language"; color: Theme.dim }
        Repeater { id: lang; property string value: "eng"; model: [{ v: "eng", t: "English" }, { v: "afr", t: "Afrikaans" }, { v: "eng+afr", t: "Both" }]
            Btn { required property var modelData; implicitHeight: 34; label: modelData.t; on: lang.value === modelData.v; onClicked: lang.value = modelData.v } }
    }
    Row { spacing: 8; visible: ex.kind === "pdf" || ex.kind === "smaller"; width: parent.width
        Txt { height: 34; width: 70; text: "Password"; color: Theme.dim }
        Field { id: pw; width: 220; implicitHeight: 34; hint: "None"; input.echoMode: TextInput.Password }
        Txt { height: 34; width: parent.width - 320; font.pixelSize: 11; color: Theme.faint; wrapMode: Text.Wrap; text: "Needed to open the copy" }
    }
    Item { width: parent.width; height: 26; visible: ex.isPdf
        MouseArea { id: lockMarks; property bool on: false; width: lr.width; height: 26; onClicked: on = !on
            Row { id: lr; spacing: 9; height: parent.height
                Rectangle { width: 20; height: 20; radius: Theme.r(6); anchors.verticalCenter: parent.verticalCenter; color: lockMarks.on ? Theme.accent : "transparent"; border.width: 2; border.color: lockMarks.on ? Theme.accent : Theme.faint
                    Ico { anchors.centerIn: parent; visible: lockMarks.on; cp: 0xF012C; size: 14; color: Theme.inkAccent } }
                Txt { height: parent.height; text: "Make highlights, drawings and signatures part of the page" } } } }
    Row { spacing: 8; width: parent.width
        Txt { height: 34; width: 70; text: "Name"; color: Theme.dim }
        Field { id: name; width: parent.width - 78 - 60 - 8; implicitHeight: 34; onAccepted: ex.go() }
        Txt { height: 34; width: 60; text: ex.now.ext; color: Theme.faint }
    }
    Row { spacing: 8; width: parent.width
        Txt { height: 34; width: 70; text: "In"; color: Theme.dim }
        Txt { height: 34; width: parent.width - 78 - 110; elide: Text.ElideMiddle; text: ex.folder.replace(Sys.home, "~") }
        Btn { implicitHeight: 34; label: "Change"; onClicked: where.open() }
    }
    FolderDialog { id: where; title: "Save in"; currentFolder: "file://" + ex.folder; onAccepted: ex.folder = Sys.local([selectedFolder])[0] || ex.folder }
    buttons: [ Btn { label: "Cancel"; onClicked: ex.close() }, Btn { label: "Save"; on: true; onClicked: ex.go() } ]
}
