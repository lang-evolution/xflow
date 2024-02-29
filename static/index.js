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

    const { recieveMessage, bufferStart, printStart, memory } = context.instance.exports;
    
    const ws = new WebSocket('ws://localhost:8000');
    ws.binaryType = "arraybuffer";
    ws.onmessage = msg => {
        const arr = new Uint8ClampedArray(memory.buffer);
        arr[bufferStart()] = 99;
        printStart();
        
        // console.log(new Int8Array(msg.data));
        // recieveMessage(clamped_array, clamped_array.byteLength);
    };

    ws.onopen = () => {
        ws.send("howdy from js");
    }
}

init();
