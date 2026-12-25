# -*- coding: utf-8 -*-
"""Password login to the TINNO BPM portal."""

from __future__ import annotations

from playwright.sync_api import Page, TimeoutError as PlaywrightTimeoutError

from cert_dialog import confirm_in_background
from config import AppConfig

LOGIN_PATH = "login.jsp"

# The portal shows WeCom QR login first; this toggle swaps in the password form.
SWITCH_TO_PASSWORD = "#pwLogin .qiehuan"
USERNAME_INPUT = "#username"
# Not type=password: the portal fakes masking with -webkit-text-security.
PASSWORD_INPUT = "#pwd"
SUBMIT_BUTTON = "input[type=submit].sub-zh"
ERROR_TIP = ".tishi"


class LoginError(RuntimeError):
    """BPM login failed."""


def _ensure_password_form(page: Page) -> None:
    if page.locator(USERNAME_INPUT).is_visible():
        return
    page.locator(SWITCH_TO_PASSWORD).click()
    try:
        page.wait_for_selector(USERNAME_INPUT, state="visible", timeout=10_000)
    except PlaywrightTimeoutError as exc:
        raise LoginError(f"Password form did not appear. url={page.url}") from exc


def _error_tip(page: Page) -> str:
    try:
        tip = page.locator(ERROR_TIP).first
        if tip.count() and tip.is_visible():
            return (tip.inner_text() or "").strip()
    except PlaywrightTimeoutError:
        pass
    return ""


def login_bpm(page: Page, cfg: AppConfig) -> None:
    """Open BPM, submit credentials, and wait until the portal home page loads.

    The site requires a personal digital certificate, so the native certificate prompt
    is confirmed in the background while the first navigation runs.
    """
    _thread, stop_confirming = confirm_in_background(deadline_s=90)
    print("[INFO] If a certificate dialog appears, click the Chrome window and press Enter once.", flush=True)
    try:
        page.goto(cfg.bpm_url, wait_until="commit", timeout=90_000)
        page.wait_for_load_state("domcontentloaded", timeout=60_000)
    except PlaywrightTimeoutError as exc:
        raise LoginError(
            f"Could not open {cfg.bpm_url}. The certificate prompt may still be waiting, "
            "or the site is unreachable outside the company network."
        ) from exc
    finally:
        stop_confirming.set()

    page.wait_for_timeout(1_500)
    if LOGIN_PATH not in page.url:
        dismiss_bpm_home_overlays(page, wait_for_notice=True)
        return

    _ensure_password_form(page)
    page.fill(USERNAME_INPUT, cfg.username)
    page.fill(PASSWORD_INPUT, cfg.password)
    page.click(SUBMIT_BUTTON)

    try:
        page.wait_for_url(lambda url: LOGIN_PATH not in url, timeout=45_000)
    except PlaywrightTimeoutError as exc:
        tip = _error_tip(page)
        detail = f" portal says: {tip}" if tip else ""
        raise LoginError(f"Login did not complete.{detail} url={page.url}") from exc

    page.wait_for_timeout(3_000)
    dismiss_bpm_home_overlays(page, wait_for_notice=True)


_NOTICE_HINT_RE = (
    r"点击图片查看详情|向下滚动继续查看|审计|通知书|专审"
)
_PROTECTED_WINDOW_RE = (
    r"工时提报|项目选择|项目成员工时|流程启动|加班餐"
)


def is_bpm_notice_overlay_text(text: str) -> bool:
    """True for irregular BPM notice overlays that block portal/timesheet UI."""
    blob = text or ""
    if any(token in blob for token in ("工时提报", "项目选择", "项目成员工时", "加班餐")):
        return False
    return any(
        token in blob
        for token in (
            "点击图片查看详情",
            "向下滚动继续查看",
            "审计",
            "通知书",
            "专审",
        )
    )


def _notice_overlay_visible(page: Page) -> bool:
    try:
        return bool(
            page.evaluate(
                """() => {
                  const hint = /点击图片查看详情|向下滚动继续查看/;
                  const nodes = Array.from(document.querySelectorAll('.x-window, .x-window-plain, div, span, td'));
                  return nodes.some((el) => hint.test((el.innerText || '').slice(0, 200)));
                }"""
            )
        )
    except Exception:
        return False


def dismiss_bpm_home_overlays(page: Page, *, wait_for_notice: bool = False) -> None:
    """Close irregular BPM notice overlays (审计通知 / 天珑通知弹窗).

    Only closes matching notice windows. Never hide arbitrary large DOM parents
    (that blanked the portal after timesheet). Protected windows such as
    工时提报项目选择器 are left alone.
    """
    rounds = 3 if wait_for_notice else 2
    total = 0
    for attempt in range(rounds):
        if wait_for_notice and attempt == 0:
            page.wait_for_timeout(800)
        try:
            page.keyboard.press("Escape")
        except Exception:
            pass
        page.wait_for_timeout(250)
        try:
            removed = page.evaluate(
                """({hintSrc, protectSrc}) => {
                  const hint = new RegExp(hintSrc);
                  const protect = new RegExp(protectSrc);
                  let closed = 0;
                  const textOf = (el) => ((el && (el.innerText || el.textContent)) || '').slice(0, 800);
                  const isNotice = (text) => hint.test(text) && !protect.test(text);
                  const clickClose = (win) => {
                    const btn = win && (
                      win.querySelector('.x-tool-close')
                      || win.querySelector('.x-tool.x-tool-close')
                      || win.querySelector('[class*="tool-close"]')
                    );
                    if (!btn) return false;
                    try { btn.click(); return true; } catch (e) { return false; }
                  };

                  if (window.Ext) {
                    Ext.ComponentMgr.all.each(function (c) {
                      try {
                        const xt = (c.getXType && c.getXType()) || '';
                        if (xt !== 'window' && xt !== 'messagebox' && xt !== 'panel') return;
                        if (c.hidden) return;
                        const text = (
                          (c.title || '') + ' ' +
                          ((c.body && c.body.dom && c.body.dom.innerText) || '')
                        ).slice(0, 800);
                        if (!isNotice(text)) return;
                        if (typeof c.close === 'function') { c.close(); closed++; return; }
                        if (typeof c.hide === 'function') { c.hide(); closed++; }
                      } catch (e) {}
                    });
                  }

                  document.querySelectorAll('.x-window, .x-window-plain').forEach((win) => {
                    const text = textOf(win);
                    if (!isNotice(text)) return;
                    if (clickClose(win)) {
                      closed++;
                      return;
                    }
                    win.style.display = 'none';
                    closed++;
                  });

                  // Hint text can sit on the notice chrome outside .x-window.
                  Array.from(document.querySelectorAll('div, span, td, a')).forEach((el) => {
                    const text = textOf(el);
                    if (!/点击图片查看详情|向下滚动继续查看/.test(text)) return;
                    let win = el.closest('.x-window') || el.closest('.x-panel') || el.parentElement;
                    for (let i = 0; i < 6 && win && win !== document.body; i++) {
                      if (clickClose(win) || (win.className || '').toString().includes('x-window')) {
                        if (!clickClose(win)) win.style.display = 'none';
                        closed++;
                        return;
                      }
                      win = win.parentElement;
                    }
                  });

                  if (closed) {
                    document.querySelectorAll('.x-mask, .ext-el-mask, .x-mask-loading, .x-shadow').forEach((el) => {
                      el.style.display = 'none';
                      closed++;
                    });
                  }
                  return closed;
                }""",
                {"hintSrc": _NOTICE_HINT_RE, "protectSrc": _PROTECTED_WINDOW_RE},
            )
            total += int(removed or 0)
        except Exception:
            pass
        for label in ("关闭", "我知道了", "知道了"):
            try:
                loc = page.get_by_role("button", name=label)
                if loc.count() and loc.first.is_visible():
                    loc.first.click(timeout=1_500)
                    page.wait_for_timeout(200)
                    total += 1
            except Exception:
                pass
        if not _notice_overlay_visible(page):
            break
        page.wait_for_timeout(600)
    if total:
        print(f"[INFO] dismissed BPM overlays count={total}", flush=True)
    page.wait_for_timeout(300)
