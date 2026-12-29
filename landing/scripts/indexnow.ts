// Tells Bing and the other search engines of indexnow.org that the pages changed. `bun run deploy`
// runs it last. The key is public: it only shows that whoever asks can also put files on the site.
const key = "a07f741b5e8abc0b7b38278e80e0cf8a";
const site = "https://tryqelem.netlify.app";

const sitemap = await (await fetch(`${site}/sitemap.xml`)).text();
const urlList = [...sitemap.matchAll(/<loc>(.*?)<\/loc>/g)].map(([, url]) => url);

// They pass the news on to each other, so one that takes it is enough. Bing is often too busy for
// sites on netlify.app. The page is live by now, so this never fails the deploy.
for (const engine of ["www.bing.com", "yandex.com", "search.seznam.cz"]) {
	const answer = await fetch(`https://${engine}/indexnow`, {
		method: "POST",
		headers: { "Content-Type": "application/json; charset=utf-8" },
		body: JSON.stringify({ host: new URL(site).host, key, urlList }),
	}).catch(() => null);
	console.log(`IndexNow: ${engine} says ${answer?.status ?? "nothing"} to ${urlList.length} pages`);
	if (answer?.ok) break;
}
