// Tells Bing and the other search engines of indexnow.org that the pages changed. `bun run deploy`
// runs it last. The key is public: it only shows that whoever asks can also put files on the site.
const key = "a07f741b5e8abc0b7b38278e80e0cf8a";
const site = "https://tryqelem.netlify.app";

const sitemap = await (await fetch(`${site}/sitemap.xml`)).text();
const urlList = [...sitemap.matchAll(/<loc>(.*?)<\/loc>/g)].map(([, url]) => url);

const answer = await fetch("https://api.indexnow.org/indexnow", {
	method: "POST",
	headers: { "Content-Type": "application/json; charset=utf-8" },
	body: JSON.stringify({ host: new URL(site).host, key, urlList }),
});
console.log(`IndexNow: ${answer.status} for ${urlList.length} pages`);
if (!answer.ok) process.exit(1);
