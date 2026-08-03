import { test, expect } from "@playwright/test";

const email = process.env.E2E_EMAIL ?? "";
const password = process.env.E2E_PASSWORD ?? "";

test("signed-out user is redirected to sign in, then reaches the dashboard", async ({ page }) => {
  await page.goto("/dashboard");
  await expect(page).toHaveURL("/auth/signin");

  const emailField = page.getByLabel("Email");
  const passwordField = page.getByLabel("Password", { exact: true });

  await emailField.fill(email);
  await passwordField.fill(password);
  // React client:load hydration can race the fill above and reset the controlled
  // input back to empty; assert the value stuck before submitting.
  await expect(emailField).toHaveValue(email);

  await page.getByRole("button", { name: "Sign in" }).click();
  await page.waitForURL("/");

  await page.getByRole("link", { name: "Dashboard" }).click();

  await expect(page.getByRole("heading", { name: "Dashboard" })).toBeVisible();
  await expect(page.getByText(email)).toBeVisible();
});
