document.addEventListener('DOMContentLoaded', () => {
    // แจ้ง Ruby ว่า UI พร้อมแล้ว
    sendMessage('ready');

    document.getElementById('btn-apply').addEventListener('click', () => {
        const data = {
            width: document.getElementById('inp-width').value,
            height: document.getElementById('inp-height').value,
            depth: document.getElementById('inp-depth').value
        };
        sendMessage('apply_changes', data);
        showStatus('Updating...');
    });

    document.getElementById('btn-close').addEventListener('click', () => {
        sendMessage('close');
    });
});

function updateUI(data) {
    if (data) {
        document.getElementById('inp-width').value = Math.round(data.width);
        document.getElementById('inp-height').value = Math.round(data.height);
        document.getElementById('inp-depth').value = Math.round(data.depth);
        showStatus('Data loaded.');
        enableInputs(true);
    }
}

function clearUI() {
    document.getElementById('inp-width').value = '';
    document.getElementById('inp-height').value = '';
    document.getElementById('inp-depth').value = '';
    showStatus('Select a RefBox');
    enableInputs(false);
}

function enableInputs(enable) {
    const inputs = document.querySelectorAll('input');
    const btn = document.getElementById('btn-apply');
    inputs.forEach(inp => inp.disabled = !enable);
    if(btn) btn.disabled = !enable;
}

function showStatus(msg) {
    const el = document.getElementById('status-msg');
    if(el) {
        el.textContent = msg;
        setTimeout(() => { el.textContent = ''; }, 3000);
    }
}