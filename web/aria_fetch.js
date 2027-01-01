// How the page reaches its music providers (docs/WEB.md).
//
// `window.ariaFetch(url, {method, headers, body})` answers
// `{status, statusText, headers: [[name, value]], body: ArrayBuffer}`.
//
// YouTube refuses requests whose Origin is another website, and accepts the
// opaque origin ("null") of a sandboxed frame. So its hosts are fetched from a
// hidden `sandbox="allow-scripts"` frame, which has no access to this page, its
// storage or its cookies; everything else is a normal fetch.
(() => {
  const framed = /(^|\.)(youtube\.com|youtubei\.googleapis\.com)$/;
  const timeout = 20000;

  const run = async (url, init) => {
    const r = await fetch(url, init);
    return {
      status: r.status,
      statusText: r.statusText,
      headers: [...r.headers],
      body: await r.arrayBuffer(),
    };
  };

  let frame;
  let nextId = 0;
  const waiting = new Map();

  const openFrame = () => frame ??= new Promise((resolve) => {
    const element = document.createElement('iframe');
    element.sandbox = 'allow-scripts';
    element.style.display = 'none';
    element.setAttribute('aria-hidden', 'true');
    element.srcdoc = `<script>
      const run = ${run};
      onmessage = async ({data: {id, url, init}}) => {
        try {
          const result = await run(url, init);
          parent.postMessage({id, result}, '*', [result.body]);
        } catch (e) {
          parent.postMessage({id, error: String(e)}, '*');
        }
      };
      parent.postMessage({ready: true}, '*');
    <\/script>`;
    addEventListener('message', ({source, data}) => {
      if (source !== element.contentWindow) return;
      if (data.ready) return resolve(element.contentWindow);
      const call = waiting.get(data.id);
      waiting.delete(data.id);
      if (data.error) call?.reject(new Error(data.error));
      else call?.resolve(data.result);
    });
    document.body.append(element);
  });

  const runFramed = async (url, {method, headers = {}, body}) => {
    // Any other header would need a preflight, and the page cannot set most of
    // what the core asks for (User-Agent, Origin, Cookie) anyway. InnerTube
    // reads the client from the JSON body and takes JSON sent as text.
    const init = {method, credentials: 'omit', referrerPolicy: 'no-referrer'};
    if (body) Object.assign(init, {body, headers: {'Content-Type': 'text/plain'}});
    const target = await openFrame();
    const id = ++nextId;
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        waiting.delete(id);
        reject(new Error('Timed out'));
      }, timeout);
      const settle = (next) => (value) => { clearTimeout(timer); next(value); };
      waiting.set(id, {resolve: settle(resolve), reject: settle(reject)});
      target.postMessage({id, url, init}, '*');
    });
  };

  // InnerTubeX reads its visitor ID from this page, which a browser may not
  // read. InnerTube hands out the same ID, answered here in the page's shape.
  const visitorPage = 'https://www.youtube.com/sw.js_data';
  const visitor = async () => {
    const answer = await runFramed('https://www.youtube.com/youtubei/v1/visitor_id?prettyPrint=false', {
      method: 'POST',
      body: JSON.stringify({context: {client: {clientName: 'WEB', clientVersion: '2.20260708.00.00'}}}),
    });
    const id = JSON.parse(new TextDecoder().decode(answer.body)).responseContext?.visitorData;
    const page = ")]}'\n" + JSON.stringify([[null, null, [[[...Array(13).fill(null), id]]]]]);
    return {...answer, body: new TextEncoder().encode(page).buffer};
  };

  const forbidden = /^(user-agent|origin|referer|cookie|accept-encoding|accept-charset|content-length|host|connection)$/i;

  window.ariaFetch = (url, init = {}) => {
    if (url === visitorPage) return visitor();
    if (framed.test(new URL(url).hostname)) return runFramed(url, init);
    const headers = Object.fromEntries(
        Object.entries(init.headers ?? {}).filter(([name]) => !forbidden.test(name)));
    return run(url, {...init, headers, signal: AbortSignal.timeout(timeout)});
  };
})();
