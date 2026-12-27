/** Keep a mutable Quill object in a component: change it through `update` so React re-renders. */
export function useQuill<T>(create: () => T): [value: T, update: <R>(change?: (value: T) => R) => R, version: number];
