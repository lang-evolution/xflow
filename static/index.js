import { WASI, File, OpenFile, ConsoleStdout, PreopenDirectory } from 'https://cdn.jsdelivr.net/npm/@bjorn3/browser_wasi_shim@0.2.19/+esm';

document.body.innerHTML = "hello from xflow";

function initWebSockets() {

    var ws = new WebSocket('ws://localhost:8000');
    ws.onmessage = msg => {
        console.log('got: ', msg);
    };

    ws.onopen = () => {
        ws.send("howdy from js");
    }
}

initWebSockets();

async function initWasm() {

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

    return context;
}

initWasm().then(context => {
    context.instance.exports.recieveMessage(1);
    // console.log(wasi);
});
