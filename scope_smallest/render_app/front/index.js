document.body.innerHTML = `
    <form class="mx-auto space-y-10 p-6 max-w-2xl" id="people-form">
        <input placeholder="First Name" class="w-full border border-zinc-600 grow text-xl p-6" id="first"/>
        <input placeholder="Last Name" class="w-full border border-zinc-600  grow text-xl p-6" id="last"/>
        <input placeholder="Email" class="w-full border border-zinc-600  grow text-xl p-6" id="email"/>
        <button type="submit" class="w-full text-xl p-6 bg-zinc-600 text-white">Submit</button>
    </form>

    <div class="flex-cols mt-20 border border-zinc-400 divide-y divide-zinc-400 mx-20" id="people-table"></div>
`;

let socket = new WebSocket('ws://127.0.0.1:3000');

let peopleForm = document.getElementById('people-form');
peopleForm.onsubmit = (event) => {
    event.preventDefault();

    let first = document.getElementById('first').value;
    let last = document.getElementById('last').value;
    let email = document.getElementById('email').value;

    console.log('sending person: ', first, last, email);
    socket.send(JSON.stringify({ type: 'Person', first, last, email, action: 'create' }));
};

let genPerson = ({ id, first, last, email }) => `
    <div id="output0" class="flex justify-between p-6 text-xl">
        <div>${id}</div>
        <div>${first}</div>
        <div>${last}</div>
        <div>${email}</div>
    </div>
`;

let peopleTable = document.getElementById('people-table');
peopleTable.innerHTML += genPerson({ id: '0', first: 'Andy', last: 'Dude', email: 'a@a.a' });
peopleTable.innerHTML += genPerson({ id: '1', first: 'Other', last: 'Dude', email: 'b@a.a' });

socket.onmessage = function(event) {
    console.log('got', event.data);
    let response = JSON.parse(event.data);
    if (response.error) {
        console.error(response.error);
    } else if(response.type === 'Person') {
        let person = response;
        peopleTable.innerHTML += genPerson(person);
    } else {
        console.log('invalid response type:', response.type);
    }
}
