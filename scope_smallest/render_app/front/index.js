document.body.innerHTML = `
  <h1 class="text-3xl font-bold underline">
    Hello world!
  </h1>
`;

let socket = new WebSocket('ws://127.0.0.1:3000');

socket.onopen = function(e) {
    console.log('on open');
    socket.send('hello');
}

socket.onmessage = function(event) {
    console.log('got', event.data);
}
