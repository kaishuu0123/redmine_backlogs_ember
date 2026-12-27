import { expect, type Locator, type Page, test } from '@playwright/test';

let errors: string[] = [];

test.beforeEach(async ({ page }) => {
  errors = [];
  page.on('pageerror', (e) => errors.push(e.message));
  page.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
  await page.goto('/login');
  await page.fill('#username', 'admin');
  await page.fill('#password', 'e2e-password');
  await page.click('#login-submit');
});

test.afterEach(() => {
  expect(errors).toEqual([]);
});

async function drag(page: Page, source: Locator, target: Locator) {
  const from = (await source.boundingBox())!;
  const to = (await target.boundingBox())!;
  await page.mouse.move(from.x + from.width / 2, from.y + from.height / 2);
  await page.mouse.down();
  await page.mouse.move(from.x + from.width / 2 + 10, from.y + from.height / 2 + 10, { steps: 3 });
  await page.mouse.move(to.x + to.width / 2, to.y + Math.min(to.height / 2, 10), { steps: 15 });
  const saved = page.waitForResponse((r) => r.request().method() === 'PUT');
  await page.mouse.up();
  expect((await saved).status()).toBe(200);
}

const subjects = (list: Locator) => list.locator('.rbx-subject').allTextContents();

test('master backlog: reorder, move to sprint, create and edit', async ({ page }) => {
  await page.goto('/rb/master_backlog/rb-e2e');
  const product = page.locator('[data-list="product"]');
  const sprint = page.locator('[data-list^="sprint-"]').first();
  await expect(product.locator('.rbx-story')).toHaveCount(3);

  await drag(page, product.getByText('Gamma'), product.locator('.rbx-story').first());
  await page.reload();
  await expect.poll(() => subjects(product)).toEqual(['Gamma', 'Alpha', 'Beta']);

  await drag(page, product.getByText('Alpha'), sprint);
  await page.reload();
  await expect(sprint.getByText('Alpha')).toBeVisible();
  await expect.poll(() => subjects(product)).toEqual(['Gamma', 'Beta']);

  await page.locator('[data-backlog="product"] .rbx-menu').hover();
  await page.locator('[data-backlog="product"]').getByRole('button', { name: 'New Story' }).click();
  await page.getByRole('dialog').getByLabel('Subject').fill('Epsilon');
  await page.getByRole('button', { name: 'Save' }).click();
  await expect(product.getByText('Epsilon')).toBeVisible();

  await product.getByText('Epsilon').click();
  await page.getByRole('dialog').getByLabel('Story points').selectOption('8');
  await page.getByRole('button', { name: 'Save' }).click();
  await expect(product.locator('.rbx-story', { hasText: 'Epsilon' }).locator('b')).toHaveText('8');
});

test('taskboard: add a task and drag it to another status', async ({ page }) => {
  await page.goto('/projects/rb-e2e/issues');
  await page.goto('/rb/projects/rb-e2e/taskboard');
  const row = page.locator('tr[data-story]', { hasText: 'Delta' });
  const cells = row.locator('[data-list]');
  await expect(cells.first().getByText('Task one')).toBeVisible();

  await drag(page, cells.first().getByText('Task one'), cells.nth(1));
  await page.reload();
  await expect(cells.nth(1).getByText('Task one')).toBeVisible();

  await row.getByRole('button', { name: 'New task' }).click();
  await page.getByRole('dialog').getByLabel('Subject').fill('Task two');
  await page.getByRole('button', { name: 'Save' }).click();
  await expect(cells.first().getByText('Task two')).toBeVisible();
});
