const container = document.getElementById('container');

// One persistent element per serverId. Position/text updates mutate the
// existing element instead of recreating it, so the pop-in animation only
// plays when a tag first appears (not on every camera movement).
const elements = new Map();   // key -> { anchor, bubble, id, name }

function createTag(key) {
    const anchor = document.createElement('div');
    anchor.className = 'idc-anchor';

    const bubble = document.createElement('div');
    bubble.className = 'idc-bubble';

    const icon = document.createElement('span');
    icon.className = 'idc-icon';
    icon.innerHTML = '<i class="fas fa-id-card"></i>';

    const id = document.createElement('span');
    id.className = 'idc-id';

    const name = document.createElement('span');
    name.className = 'idc-name';

    bubble.append(icon, id, name);
    anchor.appendChild(bubble);
    container.appendChild(anchor);

    const entry = { anchor, bubble, id, name };
    elements.set(key, entry);
    return entry;
}

window.addEventListener('message', function (event) {
    const data = event.data;
    if (data.action !== 'render') return;

    const tags = data.tags || [];
    const seen = new Set();

    for (const tag of tags) {
        seen.add(tag.key);

        const entry = elements.get(tag.key) || createTag(tag.key);

        entry.anchor.style.left = (tag.x * 100) + '%';
        entry.anchor.style.top = (tag.y * 100) + '%';

        const cls = 'idc-bubble' + (tag.presser ? ' idc-presser' : '');
        if (entry.bubble.className !== cls) entry.bubble.className = cls;

        entry.id.textContent = tag.id;
        entry.name.textContent = tag.name;
    }

    // remove tags that are no longer rendered (expired, off-screen, out of range)
    for (const [key, entry] of elements) {
        if (!seen.has(key)) {
            entry.anchor.remove();
            elements.delete(key);
        }
    }
});
