import { type DBModel, type DBString, type DBLink, Query, type DBId } from './type-db';
import { reflect } from 'typescript-rtti';

interface User extends DBModel {
    model: 'user',
    adminPrivileges?: boolean,
    email: DBString,
}

interface Post extends DBModel {
    creator: DBLink<User>,
    model: 'post',
    title: DBString,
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

interface AdminId extends DBId {}
interface AdminEmail extends DBString {}
interface AdminUser extends User { id: AdminId, email: AdminEmail, adminPrivileges: true };
interface AdminPost { model: 'post', title: string, creator: AdminId, adminEmail: AdminEmail };

Query(reflect<AdminPost>());
