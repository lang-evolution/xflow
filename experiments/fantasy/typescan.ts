
type Id = number;

interface DBModel {
    id: Id,
    model: string,
}

interface AdminUser extends DBModel {
    model: 'user',
    adminPrivileges?: true,
    email: string,
}

interface Post extends DBModel {
    creator: Id,
    model: 'post',
    title: string,
}

type DBModels = AdminUser | Post;

const data: DBModels[] = [{
    id: 0,
    model: 'user',
    email: 'random-non-admin@example.com',
}, {
    id: 1,
    creator: 2,
    model: 'post',
    title: 'RandomPost',
}, {
    id: 2,
    model: 'user',
    adminPrivileges: true,
    email: 'admin22@example.com',
}];

let admins = QueryMagic<AdminUser>(data);


// let adminPosts = QueryMagic <
