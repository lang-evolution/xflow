import { WASI, File, OpenFile, ConsoleStdout, PreopenDirectory } from 'https://cdn.jsdelivr.net/npm/@bjorn3/browser_wasi_shim@0.2.19/+esm';

async function init() {

    let fileDescriptors = [
        new OpenFile(new File([])), // stdin
        ConsoleStdout.lineBuffered(console.log),
        ConsoleStdout.lineBuffered(console.log),
        new PreopenDirectory(".", {}),
    ];
    let wasi = new WASI([], [], fileDescriptors);

    let ancestorId = "<<missing id>>";
    let idMap = { '1': document.getElementById('xflow-root') };

    var importObject = {
        wasi_snapshot_preview1: wasi.wasiImport,
        for_zig: {
            loadAncestors(ancestorsBufferStart, ancestorsBufferSize) {
                let ancestors = new Uint32Array(memory.buffer, ancestorsBufferStart, ancestorsBufferSize);
                let lastAncestor = ancestors.indexOf(0);

                if (lastAncestor === -1) {
                    console.error(`Ancestor Overflow - reached ${ancestorsBufferSize} items`);
                } else {
                    ancestorId = ancestors.slice(0, lastAncestor).map(String).join('-');
                }
            },
            renderFreeText(id, bufferStart, bufferEnd) {
                let text = getStr(bufferStart, bufferEnd);
                let newAncestor = ancestorId + '-' + id;

                let textNode = document.createTextNode(text);
                idMap[newAncestor] = textNode;
                idMap[ancestorId].appendChild(textNode);
            },
            renderElement(id, bufferStart, bufferEnd) {
                let name = getStr(bufferStart, bufferEnd);
                let newAncestor = ancestorId + '-' + id;

                let elementNode = document.createElement(name);
                elementNode.setAttribute('_xflow-ancestors', newAncestor);
                idMap[newAncestor] = elementNode;
                idMap[ancestorId].appendChild(elementNode);
            },
            renderPropOrAttribute(keyBufferStart, keyBufferEnd, valueBufferStart, valueBufferEnd, propOrAttr) {
                let key = getStr(keyBufferStart, keyBufferEnd);
                let value = getStr(valueBufferStart, valueBufferEnd);

                let target = idMap[ancestorId];

                if (propOrAttr) {
                    target[key] = value;
                } else {
                    target.setAttribute(key, value);
                }
            },
            renderSave(saveIndex) {
                let target = idMap[ancestorId];
                console.log('onsave', saveIndex, target, target.tagName);
                if (target.tagName === 'FORM') {
                    target.onsubmit = () => {
                        sendSave(saveIndex, "");

                        // prevent submit action
                        return false;
                    }
                } else {
                    target.onkeyup = () => {
                        sendSave(saveIndex, target.value);
                    }
                }
            }

            // sendActionPayload(payloadPtr, payloadLen) {
            //     const payload = new Uint8Array(memory.buffer, payloadPtr, payloadLen);
            //     ws.send(payload);
            // },
        },
    };

    const debounceTimer = 200;
    let debounceCount = 0;

    function u32ToBuffer(num) {
        const buffer = new ArrayBuffer(4);
        const view = new DataView(buffer);
        view.setUint32(0, num, true);
        return new Uint8Array(buffer);
    }

    function sendSave(saveIndex, input) {
        debounceCount += 1;
        let currentDebounceCount = debounceCount;
        setTimeout(() => {
            if (currentDebounceCount === debounceCount) {

                const encoder = new TextEncoder();
                const inputBytes = encoder.encode(input).slice(0, builtinStringLen());

                const saveIndexBytes = u32ToBuffer(saveIndex);

                const payload = new Uint8Array(saveIndexBytes.length + inputBytes.length);
                
                payload.set(saveIndexBytes, 0);
                payload.set(inputBytes, saveIndexBytes.length);

                if (inputBytes.length > builtinStringLen()) {
                    console.error(`inputBytes buffer (${inputBytes.length}) is longer than builtin string (${builtinStringLen()})\nTruncating`);
                }
                ws.send(payload);
                
                console.log(payload);
                
                console.log('todo send save', saveIndex, input);

            }
        }, debounceTimer);
    }

    const context = await WebAssembly.instantiateStreaming(fetch("/path/doesnt/matter/xflow-front.wasm"), importObject);
    wasi.start(context.instance);

    const {
        renderBufferStart,
        render,
        memory,
        builtinStringLen,
    } = context.instance.exports;

    function getStr(ptr, len) {
        const arr = new Uint8Array(memory.buffer, ptr, len);
        return new TextDecoder().decode(arr);
    }

    const ws = new WebSocket('ws://localhost:8000');
    ws.binaryType = "arraybuffer";
    ws.onmessage = msg => {
        const mem = new Uint8ClampedArray(memory.buffer);
        const arr = new Uint8ClampedArray(msg.data);
        mem.subarray(renderBufferStart()).set(arr);
        render();
    };

    ws.onopen = () => { }

    ws.onclose = () => {
        setTimeout(() => {
            // location.reload();
        }, 1000);
    }
}

init();
