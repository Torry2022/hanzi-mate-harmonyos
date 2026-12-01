export enum TaskTone { Primary, Soft, Warm }
export enum ActionTone { Primary, Secondary, Quiet, Danger }
export enum StatusTone { Info, Warm, Success, Error }

@Component
export struct AppCardLabel {
  @Prop icon: Resource = $r('sys.symbol.doc_text');
  @Prop label: string = '';

  build() {
    Row({ space: 8 }) {
      SymbolGlyph(this.icon).fontSize(20).fontColor([$r('app.color.primary')])
      Text(this.label).fontSize(17).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted'))
    }
  }
}

@Component
export struct AppHeader {
  @Prop title: string = '';
  @Prop showHome: boolean = true;
  onBack: () => void = () => {};
  onHome: () => void = () => {};

  @Builder nav(icon: Resource, label: string, action: () => void) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 7 }) {
        SymbolGlyph(icon).fontSize(23).fontColor([$r('app.color.primary')])
        Text(label).fontSize(18).fontWeight(FontWeight.Medium).fontColor($r('app.color.primary'))
      }
    }.constraintSize({ minHeight: 54 }).padding({ left: 15, right: 15, top: 12, bottom: 12 }).borderRadius(22)
      .backgroundColor($r('app.color.surface_quiet')).clip(true)
      .stateEffect(true).accessibilityText(label === '首页' ? '回首页' : label).onClick(action)
  }

  build() {
    Column({ space: 14 }) {
      Row() {
        this.nav($r('sys.symbol.chevron_left'), '返回', () => this.onBack())
        Blank()
        if (this.showHome) { this.nav($r('sys.symbol.house_fill'), '首页', () => this.onHome()) }
      }.width('100%')
      Text(this.title).width('100%').fontSize(28).fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.ink')).textAlign(TextAlign.Start)
    }.width('100%')
  }
}

@Component
export struct AppStatusCard {
  @Prop icon: Resource = $r('sys.symbol.speaker_wave_2');
  @Prop message: string = '';
  @Prop tone: StatusTone = StatusTone.Info;

  private cardColor(): Resource {
    if (this.tone === StatusTone.Warm) return $r('app.color.accent_soft');
    if (this.tone === StatusTone.Success) return $r('app.color.success_soft');
    if (this.tone === StatusTone.Error) return $r('app.color.error_soft');
    return $r('app.color.primary_soft');
  }
  private markColor(): Resource {
    if (this.tone === StatusTone.Warm) return $r('app.color.accent');
    if (this.tone === StatusTone.Success) return $r('app.color.success');
    if (this.tone === StatusTone.Error) return $r('app.color.error');
    return $r('app.color.primary');
  }

  build() {
    Row({ space: 12 }) {
      SymbolGlyph(this.icon).fontSize(25).fontColor([this.markColor()])
      Text(this.message).layoutWeight(1).fontSize(18).fontColor($r('app.color.body')).lineHeight(27)
    }.width('100%').padding(18).borderRadius(24).backgroundColor(this.cardColor())
  }
}

@Component
export struct TaskCard {
  @Prop icon: Resource = $r('sys.symbol.book');
  @Prop title: string = '';
  @Prop description: string = '';
  @Prop badge: string = '';
  @Prop tone: TaskTone = TaskTone.Soft;
  @Prop compact: boolean = false;
  onAction: () => void = () => {};

  private cardColor(): Resource {
    if (this.tone === TaskTone.Primary) return $r('app.color.primary');
    return this.tone === TaskTone.Warm ? $r('app.color.accent_soft') : $r('app.color.primary_soft');
  }
  private textColor(): Resource {
    return this.tone === TaskTone.Primary ? $r('app.color.on_primary') : $r('app.color.ink');
  }
  private iconColor(): Resource {
    if (this.tone === TaskTone.Primary) return $r('app.color.on_primary');
    return this.tone === TaskTone.Warm ? $r('app.color.accent') : $r('app.color.primary');
  }
  private iconSurface(): Resource {
    if (this.tone === TaskTone.Primary) return $r('app.color.on_primary_soft');
    return $r('app.color.surface_icon');
  }

  build() {
    Button({ type: ButtonType.Normal }) {
      Column({ space: this.compact ? 10 : 12 }) {
        Row() {
          Row() {
            SymbolGlyph(this.icon).fontSize(this.compact ? 32 : 38).fontColor([this.iconColor()])
          }.width(this.compact ? 54 : 62).height(this.compact ? 54 : 62)
            .justifyContent(FlexAlign.Center).borderRadius(this.compact ? 27 : 31)
            .backgroundColor(this.iconSurface())
          Blank()
          if (this.badge) {
            Text(this.badge).fontSize(26).fontWeight(FontWeight.Bold).fontColor(this.textColor())
          }
        }.width('100%')
        Text(this.title).width('100%').fontSize(23).fontWeight(FontWeight.Bold)
          .fontColor(this.textColor()).textAlign(TextAlign.Start)
        Text(this.description).width('100%').fontSize(17).fontColor(this.textColor())
          .opacity(this.tone === TaskTone.Primary ? 0.9 : 0.82).textAlign(TextAlign.Start)
      }.width('100%').alignItems(HorizontalAlign.Start)
    }.width('100%').constraintSize({ minHeight: this.compact ? 142 : 154 })
      .padding(this.compact ? 18 : 22).borderRadius(this.compact ? 26 : 32).backgroundColor(this.cardColor())
      .clip(true).shadow({ radius: this.tone === TaskTone.Primary ? 12 : 8,
        color: '#140E342F', offsetX: 0, offsetY: 4 })
      .stateEffect(true).accessibilityText(this.title + (this.badge ? '，' + this.badge + '个' : '') + '。' + this.description)
      .onClick(() => this.onAction())
  }
}

@Component
export struct AppActionButton {
  @Prop icon: Resource = $r('sys.symbol.speaker_wave_2');
  @Prop label: string = '';
  @Prop tone: ActionTone = ActionTone.Secondary;
  @Prop available: boolean = true;
  onAction: () => void = () => {};

  private buttonColor(): Resource {
    if (!this.available) return $r('app.color.disabled_surface');
    if (this.tone === ActionTone.Primary) return $r('app.color.primary');
    if (this.tone === ActionTone.Danger) return $r('app.color.error');
    if (this.tone === ActionTone.Quiet) return $r('app.color.surface_quiet');
    return $r('app.color.surface_card');
  }
  private contentColor(): Resource {
    if (!this.available) return $r('app.color.muted');
    if (this.tone === ActionTone.Primary || this.tone === ActionTone.Danger) return $r('app.color.on_primary');
    return $r('app.color.primary');
  }

  build() {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 10 }) {
        SymbolGlyph(this.icon).fontSize(25).fontColor([this.contentColor()])
        Text(this.label).fontSize(19).fontWeight(FontWeight.Medium).fontColor(this.contentColor())
      }.justifyContent(FlexAlign.Center)
    }.width('100%').constraintSize({ minHeight: this.tone === ActionTone.Primary ? 64 : 58 })
      .padding({ left: 16, right: 16, top: 14, bottom: 14 }).borderRadius(24)
      .backgroundColor(this.buttonColor()).clip(true)
      .shadow({ radius: this.tone === ActionTone.Quiet ? 0 : 6,
        color: '#100E342F', offsetX: 0, offsetY: 2 })
      .enabled(this.available).stateEffect(true).accessibilityText(this.label)
      .onClick(() => this.onAction())
  }
}

@Component
export struct AppQuietActionRow {
  @Prop icon: Resource = $r('sys.symbol.speaker_wave_2');
  @Prop label: string = '';
  @Prop available: boolean = true;
  @Prop showArrow: boolean = false;
  onAction: () => void = () => {};

  build() {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 12 }) {
        Row() {
          SymbolGlyph(this.icon).fontSize(24)
            .fontColor([this.available ? $r('app.color.primary') : $r('app.color.muted')])
        }.width(42).height(42).justifyContent(FlexAlign.Center)
          .borderRadius(21).backgroundColor($r('app.color.surface_icon'))
        Text(this.label).layoutWeight(1).fontSize(19).fontWeight(FontWeight.Medium)
          .fontColor(this.available ? $r('app.color.primary') : $r('app.color.muted'))
          .textAlign(TextAlign.Start)
        if (this.showArrow) {
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(20)
            .fontColor([this.available ? $r('app.color.primary') : $r('app.color.muted')])
        }
      }.width('100%')
    }.width('100%').constraintSize({ minHeight: 64 })
      .padding({ left: 14, right: 16, top: 10, bottom: 10 }).borderRadius(20)
      .backgroundColor(Color.Transparent).enabled(this.available).stateEffect(true)
      .accessibilityText(this.label).onClick(() => this.onAction())
  }
}
