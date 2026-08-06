import { test, expect } from "@playwright/test";

const email = process.env.E2E_EMAIL ?? "";
const password = process.env.E2E_PASSWORD ?? "";

test("signed-out user is redirected to sign in, then reaches the dashboard", async ({ page }) => {
  await page.goto("/dashboard");
  await expect(page).toHaveURL("/auth/signin");

  const emailField = page.getByLabel("Email");
  const passwordField = page.getByLabel("Hasło", { exact: true });

  await emailField.fill(email);
  await passwordField.fill(password);
  // React client:load hydration can race the fill above and reset the controlled
  // input back to empty; assert the value stuck before submitting.
  await expect(emailField).toHaveValue(email);

  await page.getByRole("button", { name: "Zaloguj się" }).click();
  await page.waitForURL("/");

  await page.getByRole("link", { name: "Panel" }).click();

  await expect(page.getByRole("heading", { name: "Panel" })).toBeVisible();
  await expect(page.getByRole("main").getByText(email)).toBeVisible();
});
