/* global m */
(function () {
  "use strict";

  const { Lang, Icon } = window.ZRUN;

  const CopyBlock = {
    oninit(vnode) {
      vnode.state.copied = false;
      vnode.state.timer = null;
    },
    onremove(vnode) {
      if (vnode.state.timer) clearTimeout(vnode.state.timer);
    },
    copy(vnode, text) {
      const done = () => {
        vnode.state.copied = true;
        m.redraw();
        if (vnode.state.timer) clearTimeout(vnode.state.timer);
        vnode.state.timer = setTimeout(() => {
          vnode.state.copied = false;
          m.redraw();
        }, 1800);
      };
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(text).then(done).catch(done);
      } else {
        const ta = document.createElement("textarea");
        ta.value = text;
        ta.style.position = "fixed";
        ta.style.opacity = "0";
        document.body.appendChild(ta);
        ta.select();
        try { document.execCommand("copy"); } catch (_) {}
        document.body.removeChild(ta);
        done();
      }
    },
    view(vnode) {
      const t = Lang.t();
      const { text, prefix = "$", compact = false } = vnode.attrs;
      const copied = vnode.state.copied;
      return m(
        "div",
        {
          class:
            "theme-code group relative flex items-center justify-between gap-3 w-full max-w-full min-w-0 rounded-xl bg-[#0E1015] border border-[#262A36] hover:border-[#F5A623]/50 transition-colors " +
            (compact ? "px-3.5 py-2.5" : "px-4 py-3.5"),
        },
        [
          m("div", { class: "flex items-center gap-2.5 overflow-x-auto min-w-0 flex-1 font-mono text-xs sm:text-sm whitespace-nowrap" }, [
            prefix ? m("span", { class: "theme-amber text-[#F5A623] select-none font-semibold" }, prefix) : null,
            m("code", { class: "theme-ink text-[#F4F5F7]" }, text),
          ]),
          m(
            "button",
            {
              type: "button",
              onclick: () => CopyBlock.copy(vnode, text),
              "aria-label": t.copy.aria,
              class:
                "shrink-0 inline-flex items-center gap-1.5 rounded-lg px-2.5 py-1.5 text-xs font-medium transition-colors cursor-pointer focus:outline-none focus:ring-2 focus:ring-[#F5A623] " +
                (copied
                  ? "bg-[#4ADE80]/15 text-[#16A34A] dark:text-[#4ADE80] border border-[#4ADE80]/40"
                  : "theme-elevated theme-muted bg-[#1B1E27] text-[#949BA8] hover:text-[#F4F5F7] border border-[#262A36]"),
            },
            [
              copied ? Icon("Check", { size: 13 }) : Icon("Copy", { size: 13 }),
              m("span", copied ? t.copy.done : t.copy.idle),
            ]
          ),
        ]
      );
    },
  };

  window.ZRUN.components.CopyBlock = CopyBlock;
})();
