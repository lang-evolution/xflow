document.body.innerHTML = `
    <form class="mx-auto space-y-10 p-6 max-w-2xl">
        <input placeholder="First Name" class="w-full border border-zinc-600 grow text-xl p-6" id="first-name"/>
        <input placeholder="Last Name" class="w-full border border-zinc-600  grow text-xl p-6" id="last-name"/>
        <input placeholder="Email" class="w-full border border-zinc-600  grow text-xl p-6" id="email"/>
        <button type="submit" class="w-full text-xl p-6 bg-zinc-600 text-white">Submit</button>
    </form>

    <div class="flex-cols mt-20 border border-zinc-400 divide-y divide-zinc-400 mx-20" id="people-table"></div>
`;


let genPerson = ({ first, last, email }) => `
      <div id="output0" class="flex justify-between p-6 text-xl">
        <div class="">${first}</div>
        <div class="">${last}</div>
        <div class="">${email}</div>
      </div>
`;

let socket = new WebSocket('ws://127.0.0.1:3000');

let peopleTable = document.getElementById('people-table');
peopleTable.innerHTML += genPerson({ first: 'Andy', last: 'Dude', email: 'a@a.a' });
peopleTable.innerHTML += genPerson({ first: 'Other', last: 'Dude', email: 'b@a.a' });

socket.onopen = function(e) {
    // let input0 = document.getElementById('input0');

    // input0.onkeyup = function() {
    //     socket.send(input0.value);
    // }
}

socket.onmessage = function(event) {
    let output0 = document.getElementById('output0');

    output0.innerHTML = event.data;
    console.log('got', event.data);
}
