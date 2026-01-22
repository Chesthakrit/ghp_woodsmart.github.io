function sendMessage(action, data) {
    if (window.sketchup) {
        window.sketchup.sendMessage(action, data);
    } else {
        console.log("SketchUp bridge not found:", action, data);
    }
}

document.addEventListener('DOMContentLoaded', () => {
    console.log("UI Loaded");
});
