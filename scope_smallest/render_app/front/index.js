document.body.innerHTML = `
  <input class="text-3xl font-bold p-10 m-10" id="input0"/>

  <div id="output0" class="p-10 m-10 text-3xl border border-zinc-400">
  </div>
`;

let socket = new WebSocket('ws://127.0.0.1:3000');

socket.onopen = function(e) {
    let input0 = document.getElementById('input0');
    
    input0.onkeyup = function() {
        socket.send(input0.value);
    }
}

socket.onmessage = function(event) {
    let output0 = document.getElementById('output0');

    output0.innerHTML = event.data;
    console.log('got', event.data);
}
