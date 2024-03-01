import { WASI, File, OpenFile, ConsoleStdout, PreopenDirectory } from 'https://cdn.jsdelivr.net/npm/@bjorn3/browser_wasi_shim@0.2.19/+esm';

document.body.innerHTML = "hello from xflow";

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
    };

    const context = await WebAssembly.instantiateStreaming(fetch("/path/doesnt/matter/xflow-front.wasm"), importObject);
    wasi.start(context.instance);

    const { recieveMessage, renderBufferStart, render, outputBufferStart, outputBufferSize, memory } = context.instance.exports;
    
    const ws = new WebSocket('ws://localhost:8000');
    ws.binaryType = "arraybuffer";
    ws.onmessage = msg => {
        const mem = new Uint8ClampedArray(memory.buffer);
        mem.subarray(renderBufferStart()).set(new Uint8ClampedArray(msg.data));
        render();

        const result = mem.subarray(outputBufferStart(), outputBufferStart() + outputBufferSize());
        console.log(new TextDecoder().decode(result));
    };

    ws.onopen = () => {
        ws.send("howdy from js");
    }
}

init();
