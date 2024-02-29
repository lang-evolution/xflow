document.body.innerHTML = "hello from xflow";

var ws = new WebSocket('ws://localhost:8000');
ws.onmessage = msg => {
    console.log('got: ', msg);
};

ws.onopen = () => {
    ws.send("howdy from js");
}
