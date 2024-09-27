import "reflect-metadata";
import { reflect } from 'typescript-rtti';

export interface Id { }

export interface DBModel {
    id: Id,
    model: string,
}

export function Query<T>() {
    console.log(reflect<DBModel>().as('interface').reflectedInterface);
}
