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
    var memory = new WebAssembly.Memory({
        initial: 2,
        maximum: 2,
    });

    var importObject = {
        env: {
            consoleLog: arg => console.log(arg),
            memory: memory,
        },
    };


    const context = await WebAssembly.instantiateStreaming(fetch("./zig-out/bin/xflow-front.wasm"), importObject);
    console.log(context);
}

initWasm();
