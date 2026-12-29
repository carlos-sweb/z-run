/* global m */
(function () {
  "use strict";

  const { Lang } = window.ZRUN;

  const TerminalShowcase = {
    oninit(vnode) {
      vnode.state.active = "console";
    },
    view(vnode) {
      const demos = Lang.t().demos;
      const demo = demos.find((d) => d.id === vnode.state.active) || demos[0];
      return m("div", { class: "terminal-dark w-full max-w-full min-w-0 rounded-2xl bg-[#11131A] terminal-shadow overflow-hidden border border-[#262A36]" }, [
        m("div", { class: "flex items-center justify-between gap-2 px-3 sm:px-4 py-2.5 bg-[#171A23] border-b border-[#262A36] min-w-0" }, [
          m("div", { class: "flex items-center gap-1.5 shrink-0" }, [
            m("span", { class: "w-2.5 h-2.5 rounded-full bg-[#FF5F56]/80" }),
            m("span", { class: "w-2.5 h-2.5 rounded-full bg-[#FFBD2E]/80" }),
            m("span", { class: "w-2.5 h-2.5 rounded-full bg-[#27C93F]/80" }),
          ]),
          m("div", { class: "flex items-center gap-1 overflow-x-auto min-w-0 flex-1 justify-start sm:justify-end" },
            demos.map((d) => {
              const active = d.id === demo.id;
              return m(
                "button",
                {
                  type: "button",
                  onclick: () => { vnode.state.active = d.id; },
                  class:
                    "px-2.5 py-1 rounded-md text-xs font-mono transition-colors cursor-pointer whitespace-nowrap " +
                    (active
                      ? "bg-[#F5A623]/15 text-[#F5A623] font-semibold"
                      : "text-[#949BA8] hover:text-[#F4F5F7]"),
                },
                d.label
              );
            })
          ),
        ]),
        m("div", { class: "p-4 sm:p-5 font-mono text-xs sm:text-[13px] leading-relaxed overflow-x-auto min-h-[290px] w-full max-w-full min-w-0" }, [
          demo.code
            ? m("div", { class: "mb-3 pb-3 border-b border-[#262A36]/80 text-[#E5E7EB]" }, [
                m("div", { class: "text-[11px] text-[#6B7280] mb-1.5" }, "// app.ts"),
                demo.code.map((line) => m("div", { class: "whitespace-pre" }, m.trust(line))),
              ])
            : null,
          m("div", { class: "flex items-start gap-2 mb-3 text-[#F4F5F7]" }, [
            m("span", { class: "text-[#F5A623] select-none" }, "$"),
            m("span", { class: "break-all" }, demo.cmd),
          ]),
          m("div", { class: "space-y-0.5 text-[#E5E7EB]" },
            demo.lines.map((line) => m("div", { class: "whitespace-pre" }, m.trust(line)))
          ),
        ]),
      ]);
    },
  };

  window.ZRUN.components.TerminalShowcase = TerminalShowcase;
})();
