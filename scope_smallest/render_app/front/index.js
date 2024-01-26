document.body.innerHTML = `
    <form class="mx-auto space-y-10 p-6 max-w-2xl" id="people-form">
        <input placeholder="First Name" class="w-full border border-zinc-600 grow text-xl p-6" id="first"/>
        <input placeholder="Last Name" class="w-full border border-zinc-600  grow text-xl p-6" id="last"/>
        <input placeholder="Email" class="w-full border border-zinc-600  grow text-xl p-6" id="email"/>
        <button type="submit" class="w-full text-xl p-6 bg-zinc-600 text-white">Submit</button>
    </form>

    <div class="mx-20">
        <table class="flex-cols w-full mt-20 border border-zinc-400 divide-y divide-zinc-400" id="people-table"></table>
    </div>
`;

let socket = new WebSocket('ws://127.0.0.1:3000');

let peopleForm = document.getElementById('people-form');
peopleForm.onsubmit = (event) => {
    event.preventDefault();

    let first = document.getElementById('first').value;
    let last = document.getElementById('last').value;
    let email = document.getElementById('email').value;

    console.log('sending person: ', first, last, email);
    socket.send(JSON.stringify({ action: 'Create', type: 'Person', first, last, email }));
};

let genPerson = ({ id, first, last, email }) => `
    <tr class="text-xl" id="person-row-${id}">
        <td class="p-10">${id}</td>
        <td class="p-10">${first}</td>
        <td class="p-10">${last}</td>
        <td class="p-10">${email}</td>
        <td class="p-10"><button onclick="Remove('${id}')" class="p-4 border border-zinc-400">Remove</button></td>
    </tr>
`;

function Remove(id) {
    socket.send(JSON.stringify({ action: 'Remove', id }));
    document.getElementById('person-row-' + id).remove();
}

let peopleTable = document.getElementById('people-table');

socket.onmessage = function(event) {
    console.log('got', event.data);
    let response = JSON.parse(event.data);
    if (response.removed) {
       console.log('removal successful'); 
    } else if (response.error) {
        console.error(response.error);
    } else {
        for (let person of response) {
            peopleTable.innerHTML += genPerson(person);
        }
    }
}
