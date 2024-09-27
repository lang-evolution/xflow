import { type DBModel, type Id, Query } from './type-db';

interface User extends DBModel {
    model: 'user',
    adminPrivileges?: boolean,
    email: string,
}

interface Post extends DBModel {
    creator: Id,
    model: 'post',
    title: string,
}

type DBModels = User | Post;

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

type AdminUser = { model: 'user', id: Id, adminPrivileges: true };
type AdminPost = { model: 'post', title: string, creator: AdminUser['id'] };

Query<AdminPost>();
