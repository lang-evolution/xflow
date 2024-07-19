import { WASI, File, OpenFile, ConsoleStdout, PreopenDirectory } from 'https://cdn.jsdelivr.net/npm/@bjorn3/browser_wasi_shim@0.2.19/+esm';

async function init() {

    let fileDescriptors = [
        new OpenFile(new File([])), // stdin
        ConsoleStdout.lineBuffered(console.log),
        ConsoleStdout.lineBuffered(console.log),
        new PreopenDirectory(".", {}),
    ];
    let wasi = new WASI([], [], fileDescriptors);

    var importObject = {
        wasi_snapshot_preview1: wasi.wasiImport,
        for_zig: {
            createElement(parentId, id, namePtr, nameLen, after) {
                const parent = document.getElementById("xfl-" + parentId);

                if (!parent) {
                    console.error("Unable to find element with id xfl-" + parentId);
                } else {
                    const name = getStr(namePtr, nameLen);
                    const new_element = document.createElement(name);
                    new_element.id = 'xfl-' + id;
                    if (after) {
                        parent.after(new_element);
                    } else {
                        parent.append(new_element);
                    }
                }
            },
            setAttribute(parentId, namePtr, nameLen, valuePtr, valueLen) {
                const parent = document.getElementById("xfl-" + parentId);

                if (!parent) {
                    console.error("Unable to find element with id xfl-" + parentId);
                } else {
                    const name = getStr(namePtr, nameLen);
                    const value = getStr(valuePtr, valueLen);
                    parent.setAttribute(name, value);
                }
            },
            appendFreeText(parentId, valuePtr, valueLen) {
                const parent = document.getElementById("xfl-" + parentId);

                if (!parent) {
                    console.error("Unable to find element with id xfl-" + parentId);
                } else {
                    const value = getStr(valuePtr, valueLen);
                    const newText = document.createTextNode(value);
                    parent.append(newText);
                }
            },
            addSaveHandler(parentId, saveIndex) {
                const parent = document.getElementById("xfl-" + parentId);

                if (!parent) {
                    console.error("Unable to find element with id xfl-" + parentId);
                } else {
                    const saveInputBuffer = new Uint8Array(memory.buffer, saveInputBufferStart(), saveInputBufferSize());

                    parent.onsubmit = () => {
                        const input = new TextEncoder().encodeInto('\0', saveInputBuffer);
                        saveInputRecieved(saveIndex);
                        return false;
                    };

                    parent.onkeyup = () => {
                        if (parent.value !== undefined) {
                            const input = new TextEncoder().encodeInto(parent.value + '\0', saveInputBuffer);
                            saveInputRecieved(saveIndex);
                        }
                    };
                }
            },
            addDeleteHandler(parentId, saveIndex) {
                const parent = document.getElementById("xfl-" + parentId);

                if (!parent) {
                    console.error("Unable to find element with id xfl-" + parentId);
                } else {
                    parent.onsubmit = () => {
                        deleteTriggered(saveIndex);
                        return false;
                    };

                    parent.onclick = () => {
                        deleteTriggered(saveIndex);
                        return false;
                    };
                }
            },
            sendActionPayload(payloadPtr, payloadLen) {
                const payload = new Uint8Array(memory.buffer, payloadPtr, payloadLen);
                ws.send(payload);
            },
        },
    };

    const context = await WebAssembly.instantiateStreaming(fetch("/path/doesnt/matter/xflow-front.wasm"), importObject);
    wasi.start(context.instance);

    const { renderBufferStart, render, saveInputBufferStart, saveInputBufferSize, saveInputRecieved, deleteTriggered, memory } = context.instance.exports;

    function getStr(ptr, len) {
        const arr = new Uint8Array(memory.buffer, ptr, len);
        return new TextDecoder().decode(arr);
    }

    const ws = new WebSocket('ws://localhost:8000');
    ws.binaryType = "arraybuffer";
    ws.onmessage = msg => {
        const mem = new Uint8ClampedArray(memory.buffer);
        mem.subarray(renderBufferStart()).set(new Uint8ClampedArray(msg.data));
        render();
    };

    ws.onopen = () => {}

    ws.onclose = () => {
        setTimeout(() => {
            // location.reload();
        }, 1000);
    }
}

init();
