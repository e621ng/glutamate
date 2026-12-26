import { describe, expect, it, vi } from "vitest";

const { dialogs, user } = vi.hoisted(() => ({
  dialogs: [] as FakeDialog[],
  user: { blacklist: ["wolf", "fox rating:e"] as string[] },
}));

class FakeDialog {
  constructor (public element: unknown) { dialogs.push(this); }
  open = vi.fn();
  close = vi.fn();
}

vi.mock("@/components/dialog", () => ({ default: FakeDialog }));
vi.mock("@/models/CurrentUser", () => ({ default: user }));

function render (): void {
  document.body.innerHTML = `
    <a id="blacklist-edit-link" href="#">Edit</a>
    <div id="blacklist-edit-dialog">
      <textarea id="blacklist-edit"></textarea>
      <div class="blacklist-edit-footer">
        <button id="blacklist-save">Save</button>
        <div class="blacklist-rmb-setting">
          <span class="blacklist-rmb-label">Toggle protection via RMB</span>
          <input type="checkbox" id="blacklist-rmb-toggle" class="st-toggle" />
          <label for="blacklist-rmb-toggle" class="st-toggle" role="switch">!</label>
        </div>
        <button id="blacklist-cancel">Cancel</button>
      </div>
    </div>`;
}

async function load () {
  dialogs.length = 0;
  const BlacklistQuickEdit = (await import("@/components/BlacklistQuickEdit")).default;
  void BlacklistQuickEdit.instance;
  return BlacklistQuickEdit;
}

const textarea = () => document.querySelector<HTMLTextAreaElement>("#blacklist-edit");

describe("BlacklistQuickEdit", () => {
  it("opens with the current blacklist and saves the edited one", async () => {
    render();
    user.blacklist = ["wolf", "fox rating:e"];
    await load();

    document.getElementById("blacklist-edit-link").click();
    expect(textarea().value).toBe("wolf\nfox rating:e");
    expect(dialogs[0].open).toHaveBeenCalledOnce();

    textarea().value = "wolf\ncat";
    document.getElementById("blacklist-save").click();
    expect(user.blacklist).toEqual(["wolf", "cat"]);
    expect(dialogs[0].close).toHaveBeenCalledOnce();
  });

  it("follows blacklist updates made elsewhere", async () => {
    render();
    await load();

    document.dispatchEvent(new CustomEvent("e621:blacklistUpdated", { detail: { blacklist: ["dog"] } }));
    expect(textarea().value).toBe("dog");
  });

  it("binds once, however often it is requested", async () => {
    render();
    const BlacklistQuickEdit = await load();
    expect(BlacklistQuickEdit.instance).toBe(BlacklistQuickEdit.instance);
    expect(dialogs).toHaveLength(1);
  });

  it("does nothing without the dialog", async () => {
    await load();
    expect(dialogs).toHaveLength(0);
  });

  it("persists the RMB protection toggle in local storage", async () => {
    render();
    await load();
    const toggle = document.querySelector<HTMLInputElement>("#blacklist-rmb-toggle");

    expect(toggle.checked).toBe(false);
    expect(localStorage.getItem("e6.blk.protect_rmb")).toBeNull();

    toggle.checked = true;
    toggle.dispatchEvent(new Event("change"));
    expect(localStorage.getItem("e6.blk.protect_rmb")).toBe("true");

    // Reopening the dialog stays synced with storage
    toggle.checked = false;
    document.getElementById("blacklist-edit-link").click();
    expect(toggle.checked).toBe(true);

    toggle.checked = false;
    toggle.dispatchEvent(new Event("change"));
    expect(localStorage.getItem("e6.blk.protect_rmb")).toBeNull();
  });
});
