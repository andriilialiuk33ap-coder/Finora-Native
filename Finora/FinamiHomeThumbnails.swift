import SwiftUI

/// Small pictures of the «Потік» and «Модулі» home screens for the gallery. All amounts are invented.
struct FinamiHomeThumbnail: View {
    let design: FinamiDesign
    let palette: FinamiHomePalette

    private func bar(_ width: CGFloat, _ color: Color, height: CGFloat = 5) -> some View {
        Capsule().fill(color).frame(width: width, height: height)
    }
    private func line(_ width: CGFloat) -> some View {
        HStack { bar(width, palette.ink.opacity(0.55)); Spacer(minLength: 0); bar(24, palette.ink.opacity(0.8)) }
    }
    private func amount(_ text: String, _ size: CGFloat, _ color: Color) -> some View {
        Text(text).font(.system(size: size, weight: .semibold)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
    }
    private func tile(_ color: Color, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 8).fill(color).frame(height: height)
    }
    private var title: some View {
        VStack(alignment: .leading, spacing: 5) {
            bar(54, palette.muted.opacity(0.7))
            amount("84 650 ₴", 24, palette.ink)
        }
    }

    // MARK: Docks

    private var flowDock: some View {
        HStack(spacing: 0) {
            ForEach(0..<5, id: \.self) { index in
                Group {
                    if index == 2 { Circle().fill(design.tint).frame(width: 25, height: 25) }
                    else { RoundedRectangle(cornerRadius: 3).fill(index == 0 ? design.tint : palette.muted.opacity(0.5)).frame(width: 12, height: 10) }
                }.frame(maxWidth: .infinity)
            }
        }.frame(height: 36).background(palette.surface)
    }
    private var moduleDock: some View {
        VStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 8).fill(design.tint).frame(height: 22)
            HStack(spacing: 0) {
                ForEach(0..<5, id: \.self) { index in
                    bar(18, index == 0 ? palette.ink : palette.muted.opacity(0.5), height: 4).frame(maxWidth: .infinity)
                }
            }
        }.padding(.horizontal, 10).padding(.bottom, 10)
    }

    // MARK: Потік

    private var horizon: some View {
        VStack(alignment: .leading, spacing: 12) {
            title
            ZStack(alignment: .topLeading) {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 50))
                    path.addLine(to: CGPoint(x: 40, y: 72))
                    path.addLine(to: CGPoint(x: 42, y: 12))
                    path.addLine(to: CGPoint(x: 80, y: 24))
                }.stroke(design.tint, lineWidth: 2.5)
                Path { path in
                    path.move(to: CGPoint(x: 80, y: 24))
                    path.addLine(to: CGPoint(x: 132, y: 34))
                }.stroke(design.tint, style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
                Circle().fill(design.tint).frame(width: 9, height: 9).position(x: 80, y: 24)
            }.frame(height: 84)
            line(60)
            line(44)
            line(52)
        }
    }
    private var route: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(0..<5, id: \.self) { index in
                HStack(spacing: 8) {
                    Circle().strokeBorder(design.tint, lineWidth: 2.5).frame(width: 11, height: 11)
                    if index == 1 {
                        VStack(alignment: .leading, spacing: 6) {
                            bar(50, palette.fill(0).ink.opacity(0.8))
                            amount("84 650 ₴", 18, palette.fill(0).ink)
                        }.padding(9).frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.fill(0).color, in: RoundedRectangle(cornerRadius: 12))
                    } else { line(CGFloat(38 + index * 4)).frame(height: 22) }
                }
            }
        }
    }
    private var stack: some View {
        VStack(alignment: .leading, spacing: 12) {
            title
            HStack(alignment: .top, spacing: 10) {
                VStack(spacing: 2) {
                    Rectangle().fill(palette.fill(0).color).frame(height: 84)
                    Rectangle().fill(palette.fill(1).color).frame(height: 26)
                    Rectangle().fill(palette.fill(2).color).frame(height: 18)
                    Rectangle().fill(palette.fill(3).color).frame(height: 26)
                }.frame(width: 48).clipShape(RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 16) {
                    amount("23 000 ₴", 17, palette.ink).padding(.top, 30)
                    Spacer(minLength: 0)
                    line(26)
                    line(18)
                    line(24)
                }.frame(height: 152)
            }
        }
    }
    private var bars: some View {
        let widths: [CGFloat] = [132, 44, 16]
        return VStack(alignment: .leading, spacing: 12) {
            title
            ForEach(widths.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 5) {
                    line(CGFloat(56 - index * 8))
                    RoundedRectangle(cornerRadius: 4).fill(palette.fill(index).color).frame(width: widths[index], height: 14)
                }
            }
            line(58).padding(.top, 8)
        }
    }

    // MARK: Модулі

    private var mosaic: some View {
        let heights: [CGFloat] = [8, 34, 6, 14, 12, 18, 8, 22, 12]
        return VStack(spacing: 6) {
            tile(palette.fill(0).color, height: 64)
                .overlay(alignment: .leading) { amount("84 650 ₴", 20, palette.fill(0).ink).padding(.horizontal, 10) }
            HStack(spacing: 6) {
                tile(palette.fill(1).color, height: 76)
                VStack(spacing: 6) { tile(palette.surface, height: 35); tile(palette.surface, height: 35) }
            }
            tile(palette.surface, height: 56).overlay {
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(heights.indices, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 2).fill(index == heights.count - 1 ? design.tint : palette.track).frame(width: 9, height: heights[index])
                    }
                }
            }
        }
    }
    private var heat: some View {
        let shades = [1, 4, 0, 1, 2, 3, 2, 1, 2, 0, 1, 2, 3, 2, 1, 0, 2]
        return VStack(alignment: .leading, spacing: 10) {
            title
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(15), spacing: 3), count: 7), spacing: 3) {
                ForEach(0..<35, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 4).fill(index < shades.count ? palette.fill(shades[index]).color : Color.clear)
                        .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(palette.line, lineWidth: index < shades.count ? 0 : 1) }
                        .frame(height: 15)
                }
            }.padding(5).background(palette.surface, in: RoundedRectangle(cornerRadius: 8))
            tile(palette.fill(2).color, height: 42)
        }
    }
    private var levels: some View {
        let heights: [CGFloat] = [48, 104, 72]
        return VStack(alignment: .leading, spacing: 10) {
            title
            HStack(spacing: 6) {
                ForEach(heights.indices, id: \.self) { index in
                    Rectangle().fill(palette.track).frame(height: 118)
                        .overlay(alignment: .bottom) { Rectangle().fill(palette.fill(index).color).frame(height: heights[index]) }
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            tile(palette.surface, height: 34)
        }
    }
    private func half(_ text: String, _ color: Color, _ ink: Color) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            bar(34, ink.opacity(0.8))
            amount(text, 14, ink)
            ForEach(0..<4, id: \.self) { index in
                VStack(alignment: .leading, spacing: 4) {
                    bar(CGFloat(28 + index * 4), ink.opacity(0.5), height: 4)
                    bar(40, ink.opacity(0.85), height: 6)
                }
            }
            Spacer(minLength: 0)
        }.padding(8).frame(maxWidth: .infinity, alignment: .leading).frame(height: 214).background(color)
    }
    private var split: some View {
        HStack(spacing: 0) {
            half("84 650 ₴", palette.surface, palette.ink)
            half("82 671 ₴", palette.fill(0).color, palette.fill(0).ink)
        }.clipShape(RoundedRectangle(cornerRadius: 10))
    }

    // MARK: Build 126

    private var hero: Bool { [.crimsonPulse, .auroraSurface, .bankClassic].contains(design) }
    private var reference: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { amount("Finami", 13, palette.ink); Spacer(minLength: 0); Capsule().fill(palette.fill(1).color).frame(width: 36, height: 12) }
            VStack(alignment: .leading, spacing: 6) {
                bar(40, (hero ? palette.fill(0).ink : palette.muted).opacity(0.7))
                amount("148 520 ₴", 18, hero ? palette.fill(0).ink : palette.ink)
            }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(hero ? palette.fill(0).color : (design == .bentoAnalytics ? finamiPaletteColor(0x0F172A) : palette.surface), in: RoundedRectangle(cornerRadius: 12))
            if [.gridPrecision, .titaniumMono, .bentoAnalytics].contains(design) {
                HStack(spacing: 8) { tile(palette.surface, height: 38); tile(design == .bentoAnalytics ? palette.fill(1).color : palette.surface, height: 38) }
            }
            VStack(spacing: 8) { line(60); line(50); line(66) }.padding(10).background(palette.surface, in: RoundedRectangle(cornerRadius: 12))
        }
    }
    private var referenceDock: some View {
        HStack(spacing: 4) {
            ForEach(0..<5, id: \.self) { index in Capsule().fill(index == 0 ? palette.fill(1).color : palette.muted.opacity(0.25)).frame(height: 14) }
        }.padding(6).background(palette.surface, in: RoundedRectangle(cornerRadius: 12)).padding(.horizontal, 10).padding(.bottom, 10)
    }

    // MARK: Тест основного

    private var clear: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                bar(60, palette.muted.opacity(0.7))
                amount("1 120 ₴", 24, palette.ink)
                ZStack(alignment: .leading) { bar(130, palette.track, height: 6); bar(86, design.tint, height: 6) }
            }.padding(10).frame(maxWidth: .infinity, alignment: .leading).background(palette.surface, in: RoundedRectangle(cornerRadius: 10))
            HStack(spacing: 0) {
                ForEach(0..<4, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 8).fill(palette.surface).frame(width: 28, height: 28).overlay { bar(12, design.tint, height: 3) }.frame(maxWidth: .infinity)
                }
            }
            VStack(spacing: 10) { line(70); line(56); line(64) }.padding(10).background(palette.surface, in: RoundedRectangle(cornerRadius: 10))
        }
    }

    @ViewBuilder private var content: some View {
        switch design {
        case .horizon: horizon
        case .monthRoute: route
        case .monthStack: stack
        case .accountBars: bars
        case .mosaic: mosaic
        case .heatMap: heat
        case .levels: levels
        case .gridPrecision, .ledgerCompact, .titaniumMono, .studioCrisp, .crimsonPulse, .auroraSurface, .bentoAnalytics, .bankClassic: reference
        case .testMain: clear
        default: split
        }
    }
    var body: some View {
        VStack(spacing: 0) {
            content.padding(.horizontal, 12).padding(.top, 20)
            Spacer(minLength: 0)
            if design.isReference { referenceDock } else if design.isModuleHome { moduleDock } else { flowDock }
        }.background(palette.background)
    }
}
