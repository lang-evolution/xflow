import "reflect-metadata";

export interface DBId { }
export interface DBString { }
export interface DBNumber { }

export interface DBLink<T> {}

export interface DBModel {
    id: DBId,
    model: string,
}

export function Query({ reflectedInterface }: any) {
    let props = reflectedInterface.properties;
    let prop = props[2];

    // delete prop._class;
    // console.log(prop.type);
    // console.log(prop.type.ref);
    // console.log(prop.type._ref);
    console.log(prop.type.reflectedInterface);
    
    // for (let prop of reflectedInterface.properties) {
    //     if (prop.type.kind == 'literal') {
    //         console.log('lit');
    //     }
    //     console.log(prop.name, ' -- ', prop.type.kind);
    //     // console.log(prop.class._class.name);
    // }
}
