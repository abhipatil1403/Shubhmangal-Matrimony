import { mkdir } from "node:fs/promises";
import { chromium } from "playwright-core";

const browser = await chromium.launch({ executablePath: process.env.PUBLIC_ENQUIRY_SMOKE_BROWSER, headless: true });
let phase = "load the isolated website";
try {
  const page = await browser.newPage({ viewport: { width: 1280, height: 900 } });
  page.setDefaultTimeout(25_000);
  await page.goto("http://127.0.0.1:4180/");
  await page.getByRole("heading", { name: "Matrimony for the Lingayat community" }).waitFor();
  const language = page.getByRole("combobox", { name: "Language" });
  await language.selectOption("mr");
  await page.getByRole("heading", { name: "लिंगायत समाजासाठी विवाह सेवा" }).waitFor();
  await page.getByRole("combobox", { name: "भाषा" }).selectOption("kn");
  await page.getByRole("heading", { name: "ಲಿಂಗಾಯತ ಸಮುದಾಯಕ್ಕಾಗಿ ವಿವಾಹ ಸೇವೆ" }).waitFor();
  await page.getByRole("combobox", { name: "ಭಾಷೆ" }).selectOption("en");

  phase = "verify responsive composition";
  await mkdir("test-results", { recursive: true });
  await page.screenshot({ path: "test-results/public-enquiry-desktop.png", fullPage: true });
  await page.setViewportSize({ width: 390, height: 844 });
  if (await page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth)) throw new Error();
  await page.screenshot({ path: "test-results/public-enquiry-narrow.png", fullPage: true });

  phase = "submit the synthetic enquiry through the actual form";
  await page.getByRole("link", { name: "Get in touch" }).click();
  await page.getByLabel("Name (optional)").fill("Synthetic browser visitor");
  await page.getByLabel("Reply email").fill("site-browser@example.test");
  await page.getByLabel("What is your enquiry about?").selectOption("privacy");
  await page.getByLabel("Your message").fill("This is a synthetic enquiry from the browser smoke test.");
  await page.getByRole("checkbox", { name: "I agree that Shubhmangal Matrimony may use these details to reply to this enquiry." }).check();
  await page.getByRole("button", { name: "Send enquiry", exact: true }).click();
  await page.getByText("Your enquiry was received.", { exact: true }).waitFor();
  if (await page.getByLabel("Reply email").inputValue() !== "") throw new Error();
  console.log("Chromium verified public form submission, responsive layout, language switching and clearing the submitted values.");
} catch {
  console.error(`Public Chromium smoke failed while attempting to ${phase}.`);
  process.exitCode = 1;
} finally {
  await browser.close();
}
