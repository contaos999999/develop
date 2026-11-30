// Runs the published HML application without forwarding privileged environment variables.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { pathToFileURL } from "node:url";

const frontend = "https://contaos-41-hml.vercel.app";
const backend = "https://gklhhhyosgasnyoxlrui.supabase.co";
let stage = "SETUP";

async function validarAtor(browser, ator, outro) {
  const context = await browser.newContext({ serviceWorkers: "block" });
  try {
    await context.route("**/*", async (route) => {
      const origin = new URL(route.request().url()).origin;
      return origin === frontend || origin === backend ? route.continue() : route.abort();
    });
    const page = await context.newPage();
    page.setDefaultTimeout(12_000);
    stage = "AUTH";
    await page.goto(frontend + "/login");
    assert.equal(new URL(page.url()).origin, frontend);
    await page.locator("#login-email").fill(ator.email);
    await page.locator("#login-senha").fill(ator.password);
    const authenticator = page.waitForResponse((response) => {
      const url = new URL(response.url());
      return url.origin === backend && url.pathname === "/auth/v1/token"
        && response.request().method() === "POST";
    });
    await page.getByRole("button", { name: /^entrar$/i }).click();
    assert.equal((await authenticator).status(), 200);
    await page.waitForURL((url) => url.origin === frontend && url.pathname !== "/login");
    stage = "ORG";
    if (new URL(page.url()).pathname === "/selecionar-organizacao") {
      await page.getByText(ator.label, { exact: true }).click();
      await page.waitForURL((url) => url.origin === frontend && url.pathname !== "/selecionar-organizacao");
    }
    const timeline = (competencia) => frontend + "/competencias/" + competencia + "/linha-do-tempo-externa";
    stage = "TIMELINE";
    await page.goto(timeline(ator.competence));
    await page.getByRole("heading", { name: "Linha do tempo externa" }).waitFor();
    await page.getByRole("heading", { name: "Apresentação", exact: true }).waitFor();
    stage = "ORIGIN";
    const link = page.locator('a[href$="/apresentacoes/' + ator.presentation + '"]');
    assert.equal(await link.count(), 1);
    await link.click();
    await page.waitForURL((url) => url.origin === frontend
      && url.pathname.endsWith("/apresentacoes/" + ator.presentation));
    stage = "BACK";
    await page.goBack();
    await page.getByRole("heading", { name: "Linha do tempo externa" }).waitFor();
    stage = "ISOLATION";
    await page.goto(timeline(outro.competence));
    await page.getByText("Você não tem acesso à linha do tempo desta competência.", { exact: true }).waitFor();
    assert.equal(await page.getByRole("heading", { name: "Apresentação", exact: true }).count(), 0);
  } finally {
    await context.close();
  }
}

try {
  const [a, b] = JSON.parse(await readFile(process.argv[2], "utf8"));
  const { chromium } = await import(pathToFileURL(process.env.CONTAOS_PLAYWRIGHT_MODULE).href);
  const browser = await chromium.launch();
  try {
    await validarAtor(browser, a, b);
    await validarAtor(browser, b, a);
  } finally {
    await browser.close();
  }
  console.log("V2_77B_BROWSER_PRESENTATION_RLS_PASS");
} catch {
  console.error("V2_77B_BROWSER_FAILED " + stage);
  process.exitCode = 1;
}
