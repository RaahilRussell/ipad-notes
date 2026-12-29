#!/bin/bash
# TEMPORARY: the two-finger tests on the version before the audit, and on this one with parts put back.
old=34e3769; now=$(git rev-parse HEAD)
two() { PART=$1 tools/test-app.sh screens -only-testing:UITests/ChecklistTests/testTwoFingerTapUndoes -only-testing:UITests/WritingTests/testPinchAndTapsLeaveNoInk > build/out-$1.txt; echo "PATTERN compare $1: $(grep -c ' passed' build/out-$1.txt) passed"; grep -E "error:|Test Case" build/out-$1.txt | cut -c1-260; ! grep -q "error:" build/out-$1.txt; }
mkdir -p build
git checkout -q $old -- App Sources; two before || exit 0
git checkout -q $now -- App Sources
python3 - <<'P'
import re
p='App/Notes/Editor/EditorScreen.swift'; s=open(p).read()
s=s.replace("            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }\n","")
s=s.replace("ViewThatFits(in: .horizontal) { v; ScrollView(.horizontal, showsIndicators: false) { v }.fixedSize(horizontal: false, vertical: true) }.card()","ScrollView(.horizontal, showsIndicators: false) { v }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: 760).card()")
open(p,'w').write(s)
p='App/Notes/Ask/AskSidebar.swift'; s=open(p).read()
s=s.replace(".animation(nil, value: ask.isOpen)",""); open(p,'w').write(s)
P
two layout && exit 0
git checkout -q $now -- App Sources
git checkout -q $old -- App/Notes/Editor/PageView.swift App/Notes/Editor/PageCanvas.swift App/Notes/Editor/PageStackView.swift
two page
