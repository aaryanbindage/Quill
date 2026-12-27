import { useCallback, useReducer, useRef } from "react";

/**
 * Keep a mutable Quill object in a React component.
 *
 *   const [cart, update] = useQuill(() => new Cart());
 *   <button onClick={() => update((c) => c.add(item, 1))}>Add</button>
 *
 * Quill objects change in place, which React can't see, so make every change through
 * `update`: it runs your function, then re-renders. `version` goes up by one on each
 * update; put it in the dependency list of useMemo / useEffect that read the object.
 */
export function useQuill(create) {
  const ref = useRef(null);
  if (ref.current === null) ref.current = create();
  const [version, bump] = useReducer((n) => n + 1, 0);
  const update = useCallback((fn) => {
    const result = fn ? fn(ref.current) : undefined;
    bump();
    return result;
  }, []);
  return [ref.current, update, version];
}
