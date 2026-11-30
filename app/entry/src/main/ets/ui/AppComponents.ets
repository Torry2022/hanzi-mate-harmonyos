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
    }.constraintSize({ minHeight: 54 }).padding({ left: 13, right: 13, top: 12, bottom: 12 }).borderRadius(14)
      .backgroundColor($r('app.color.surface_card')).border({ width: 1, color: $r('app.color.hairline') })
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
    }.width('100%').padding(16).borderRadius(16).backgroundColor(this.cardColor())
      .border({ width: 1, color: $r('app.color.hairline') })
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

  build() {
    Button({ type: ButtonType.Normal }) {
      Column({ space: this.compact ? 10 : 12 }) {
        Row() {
          SymbolGlyph(this.icon).fontSize(this.compact ? 34 : 42).fontColor([this.iconColor()])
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
      .padding(this.compact ? 16 : 20).borderRadius(20).backgroundColor(this.cardColor())
      .border({ width: this.tone === TaskTone.Primary ? 0 : 1, color: $r('app.color.hairline') })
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
      .padding({ left: 14, right: 14, top: 14, bottom: 14 }).borderRadius(14)
      .backgroundColor(this.buttonColor())
      .border({ width: this.tone === ActionTone.Primary || this.tone === ActionTone.Danger ? 0 : 1,
        color: $r('app.color.hairline') })
      .enabled(this.available).stateEffect(true).accessibilityText(this.label)
      .onClick(() => this.onAction())
  }
}
