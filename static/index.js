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

    var importObject = {
        wasi_snapshot_preview1: wasi.wasiImport,
        for_zig: {
            loadAncestors(ancestorsBufferStart, ancestorsBufferSize) {
                let ancestors = new Uint32Array(memory.buffer, ancestorsBufferStart, ancestorsBufferSize);

                ancestorId = 'xfl';

                for (let ancestor of ancestors) {
                    if (ancestor === 0) {
                        break;
                    }

                    ancestorId += '-' + ancestor;
                }
            },
            renderFreeText(bufferStart, bufferEnd) {
                let text = getStr(bufferStart, bufferEnd);
                console.log(text, ancestorId);

                let textNode = document.createTextNode(text);
                document.getElementById(ancestorId).appendChild(textNode);
            }

            // sendActionPayload(payloadPtr, payloadLen) {
            //     const payload = new Uint8Array(memory.buffer, payloadPtr, payloadLen);
            //     ws.send(payload);
            // },
        },
    };

    const context = await WebAssembly.instantiateStreaming(fetch("/path/doesnt/matter/xflow-front.wasm"), importObject);
    wasi.start(context.instance);

    const {
        renderBufferStart,
        render,
        memory,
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
