import SwiftUI
import UIKit

struct RpgInventory: View {
    static let loop: Double = 16
    var autoPlay = false
    @Environment(\.accessibilityReduceMotion) private var calm
    @Namespace private var flight
    @Namespace private var selection
    @State private var choice = 2
    @State private var tab = 2
    @State private var inventory = false
    @State private var sorted = false
    @State private var equipped: String? = "life"
    @State private var modal = false
    @State private var modalIndex = 0
    @State private var pending: String? = "life"
    @State private var drag: CGFloat = 0
    @State private var dragVelocity: Double = 0
    @State private var dragSample = Date.distantPast
    @State private var sloshForce: Double = 2.6
    @State private var impulse = Date.distantPast
    @State private var burst = Date.distantPast
    @State private var burstPoint = CGPoint(x:344,y:501)
    @State private var burstTint = "49C4FF"
    @State private var burstPower: Float = 0.6
    @State private var chapterBurst = Date.distantPast
    @State private var chapterBurstPoint = CGPoint.zero
    @State private var chapterBurstPower: Float = 0.24
    @State private var modalBurst = Date.distantPast
    @State private var modalBurstPoint = CGPoint.zero
    @State private var touched = 0
    @State private var entered = false
    @State private var lastTouch = Date.distantPast
    @State private var flyLift: CGFloat = 0
    @State private var flyerID: String?
    @State private var liftedID: String?
    @State private var cardImpulses: [String:RpgInventoryImpulse] = [:]
    @State private var flightFrame = CGRect.zero
    @State private var viewport = CGSize(width:402,height:874)
    @State private var safeTop: CGFloat = 59
    @State private var safeBottom: CGFloat = 34
    @State private var flightGeneration = 0

    private let answers = ["Break the seal using a spell", "Read the runes carefully first", "Leave and return with help"]
    private var stats: [String] { [["58/100","320","-3","-1"],["72/100","300","-1","+4"],["72/100","320","-1","+2"]][choice] }
    private var xp: Double { [0.9,0.76,0.62][choice] }
    private var ordered: [RpgInventoryPotion] {
        sorted ? RpgInventoryPotion.all.sorted { $0.qty == $1.qty ? $0.name < $1.name : $0.qty > $1.qty } : RpgInventoryPotion.all
    }
    private var motion: Animation? { calm ? nil : .spring(response: 0.56, dampingFraction: 0.86) }

    var body: some View {
        GeometryReader { safeGeometry in
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let top = safeGeometry.safeAreaInsets.top > 0 ? safeGeometry.safeAreaInsets.top : 59
            let bottom = safeGeometry.safeAreaInsets.bottom > 0 ? safeGeometry.safeAreaInsets.bottom : 34
            ZStack(alignment: .topLeading) {
                backdrop(w: w, h: h)
                chapter(w: w, h: h, top: top, bottom: bottom)
                    .offset(x: inventory ? -w * 0.28 : 0).opacity(inventory ? 0.4 : 1)
                    .allowsHitTesting(!inventory)
                    .accessibilityHidden(inventory || modal)
                    .blur(radius: modal ? 9 : 0)
                if inventory {
                    inventoryScreen(w:w,h:h,top:top)
                        .transition(.move(edge:.trailing)).blur(radius:modal ? 9 : 0)
                        .accessibilityHidden(modal)
                }
                if modal { potionModal(w: w, h: h, top: top).zIndex(5) }
                if let p = RpgInventoryPotion.named(flyerID) {
                    Color.clear.frame(width:flightFrame.width,height:flightFrame.height)
                        .matchedGeometryEffect(id:"flying-bottle",in:flight,isSource:true)
                        .position(x:flightFrame.midX,y:flightFrame.midY).allowsHitTesting(false)
                    RpgInventoryBottle(potion:p,impulse:impulse,force:sloshForce,glow:0.9)
                        .frame(width:156,height:187)
                        .matchedGeometryEffect(id:"flying-bottle",in:flight,isSource:false)
                        .allowsHitTesting(false).accessibilityHidden(true).zIndex(10)
                }
                RpgInventoryMagic(tint:burstTint,calm:calm,burst:burst,point:burstPoint,power:burstPower)
                    .frame(width:w,height:h).zIndex(20)
            }
            .frame(width: w, height: h, alignment: .topLeading)
            .clipped()
            .onAppear { viewport=g.size;safeTop=top;safeBottom=bottom }
            .onChange(of:g.size) { _,size in viewport=size;safeTop=top;safeBottom=bottom }
            .simultaneousGesture(TapGesture().onEnded { touch() })
            .simultaneousGesture(DragGesture(minimumDistance:10).onChanged { _ in touch() })
            .task(id: touched) {
                guard autoPlay, !calm else { entered = true; return }
                if touched > 0 {
                    try? await Task.sleep(for: .seconds(2))
                    guard !Task.isCancelled else { return }
                    withAnimation(motion) { reset() }
                    try? await Task.sleep(for: .seconds(0.6))
                }
                while !Task.isCancelled {
                    let start = Date()
                    let events: [(Double, Int)] = [(0.26,0),(1.5,1),(2.7,2),(3.5,3),(5.3,4),(6.4,5),(7.4,6),(9,7),(10.5,8),(11.6,9),(12.8,10),(13.7,11),(14.7,12)]
                    for (at, event) in events {
                        let delay = at - Date().timeIntervalSince(start)
                        if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
                        guard !Task.isCancelled else { return }
                        withAnimation(motion) { autoplay(event) }
                    }
                    let delay = Self.loop - Date().timeIntervalSince(start)
                    if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
                    guard !Task.isCancelled else { return }
                    reset()
                }
            }
            .onChange(of: calm) { _, value in if value { touched += 1; entered = true } }
        }
        .ignoresSafeArea()
        }
        .preferredColorScheme(.dark)
    }

    private func touch() {
        guard Date().timeIntervalSince(lastTouch) > 0.15 else { return }
        lastTouch = Date(); touched += 1
    }
    private func act(_ update: () -> Void) {
        touch(); UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(motion) { update() }
    }
    private func reset() {
        choice = 2; tab = 2; inventory = false; sorted = false; equipped = "life"
        pending = "life"; modal = false; modalIndex = 0; entered = true; drag = 0
        impulse = .distantPast; burst = .distantPast; flyLift = 0;flyerID=nil;liftedID=nil;cardImpulses=[:];flightGeneration += 1
    }
    private func autoplay(_ n: Int) {
        switch n {
        case 0: entered = true
        case 1: choice = 0; chapterBurstPoint=CGPoint(x:viewport.width-58,y:safeTop+442);chapterBurstPower=0.24;chapterBurst = Date()
        case 2: open("life")
        case 3: modalIndex = 2; impulse = Date()
        case 4: pending = "clarity"; impulse = Date();sloshForce=2.2;let r=modalBottleRect();modalBurstPoint=CGPoint(x:r.midX,y:r.minY+r.height*0.55);modalBurst = Date()
        case 5: close(save: true)
        case 6: inventory = true
        case 7: toggleSort()
        case 8: open("clarity")
        case 9: modalIndex=3; impulse=Date()
        case 10: close(save:false)
        case 11: inventory=false
        default: reset()
        }
    }

    private func modalBottleRect() -> CGRect {
        let w=viewport.width, h=viewport.height, cardW=min(228,w-128)
        let panelTop=max(safeTop+96,(h-510)/2+22), bh:CGFloat=187, bw:CGFloat=156
        return CGRect(x:34+(cardW-bw)/2,y:panelTop+25,width:bw,height:bh)
    }
    private func sourceBottleRect(_ id: String) -> CGRect {
        let w=viewport.width
        if inventory {
            let cw=(w-65)/2, ch=(cw*1.16).rounded(), bh=ch-44, bw=(bh*640/768).rounded()
            let i=ordered.firstIndex { $0.id == id } ?? 0
            return CGRect(x:26+CGFloat(i%2)*(cw+13)+(cw-bw)/2,y:safeTop+106+CGFloat(i/2)*(ch+18),width:bw,height:bh)
        }
        let slotsTop=safeTop+184+199+31+198+24
        return CGRect(x:w/2-33.5,y:slotsTop+35.5-80*0.61,width:67,height:80)
    }
    private func open(_ id: String?) {
        modalIndex = RpgInventoryPotion.all.firstIndex { $0.id == id } ?? 0
        pending = equipped; impulse = Date(); sloshForce = -2.6
        liftedID=id
        flightGeneration += 1
        let token = flightGeneration
        if !calm, let id {
            flyerID=id;flightFrame=sourceBottleRect(id)
            Task { @MainActor in
                await Task.yield()
                guard flightGeneration == token else { return }
                withAnimation(motion) { modal=true;flightFrame=modalBottleRect().offsetBy(dx:0,dy:-64) }
                try? await Task.sleep(for:.seconds(0.15))
                guard flightGeneration == token else { return }
                withAnimation(motion) { flightFrame=modalBottleRect() }
                try? await Task.sleep(for:.seconds(0.61))
                guard flightGeneration == token else { return }
                flyerID=nil;impulse=Date();sloshForce=1.8
            }
        } else { modal=true }
    }
    private func close(save: Bool) {
        let target = inventory ? RpgInventoryPotion.all[modalIndex].id : (save ? pending : equipped)
        if save { equipped = pending }
        if !calm, let target, let at = RpgInventoryPotion.all.firstIndex(where: { $0.id == target }), at != modalIndex {
            modalIndex = at; impulse = Date()
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(0.38))
                beginReturn(target)
            }
        } else { beginReturn(target) }
    }
    private func beginReturn(_ target: String?) {
        flightGeneration += 1
        let token=flightGeneration
        guard !calm, let target else {
            withAnimation(motion) { modal=false;flyerID=nil;liftedID=nil;drag=0 }
            return
        }
        flyerID=target;liftedID=target;flightFrame=modalBottleRect();impulse=Date();sloshForce=2.4
        let dest=sourceBottleRect(target)
        Task { @MainActor in
            await Task.yield()
            guard flightGeneration == token else { return }
            withAnimation(motion) { modal=false;drag=0;flightFrame=CGRect(x:dest.minX,y:min(dest.minY,flightFrame.minY)-64,width:dest.width,height:dest.height) }
            try? await Task.sleep(for:.seconds(0.15))
            guard flightGeneration == token else { return }
            withAnimation(motion) { flightFrame=dest }
            try? await Task.sleep(for:.seconds(0.59))
            guard flightGeneration == token else { return }
            flyerID=nil;liftedID=nil;impulse=Date();sloshForce=2.8
            if inventory { cardImpulses[target]=RpgInventoryImpulse(date:Date(),force:2.6) }
            burstPoint=CGPoint(x:dest.midX,y:dest.minY+dest.height*0.6);burstPower=inventory ? 0.5 : 0.6;burstTint=RpgInventoryPotion.named(target)?.tint ?? "49C4FF";burst=Date()
            UIImpactFeedbackGenerator(style:.light).impactOccurred()
        }
    }

    private func toggleSort() {
        let before=ordered
        withAnimation(calm ? nil : .spring(response:0.46,dampingFraction:0.74)) { sorted.toggle() }
        let after=ordered,cw=(viewport.width-65)/2,ch=(cw*1.16).rounded()
        for (i,p) in after.enumerated() {
            guard let old=before.firstIndex(where:{$0.id == p.id}) else { continue }
            let dx=CGFloat(i%2-old%2)*(cw+13)+CGFloat(i/2-old/2)*(ch+18)*0.3
            if abs(dx)>1 { cardImpulses[p.id]=RpgInventoryImpulse(date:Date(),force:max(-4,min(4,Double(dx)/45))) }
        }
    }
    private func backdrop(w: CGFloat, h: CGFloat) -> some View {
        ZStack {
            RpgInventoryStyle.color("050D16")
            RpgInventoryStyle.asset("backdrop.jpg").resizable().scaledToFill().frame(width:w,height:h).clipped()
            LinearGradient(stops: [.init(color:RpgInventoryStyle.color("050F18").opacity(208.0/255),location:0),.init(color:RpgInventoryStyle.color("050F18").opacity(154.0/255),location:0.42),.init(color:RpgInventoryStyle.color("050F18").opacity(48.0/255),location:0.75),.init(color:.clear,location:1)], startPoint:.top,endPoint:.bottom)
        }.frame(width:w,height:h)
    }
    private func panel(_ width:CGFloat=150,depth:CGFloat=23,radius:CGFloat=18,glow:Bool=false) -> some View {
        RpgInventoryNotchSurface(width:width,depth:depth,edge:depth,radius:radius,glow:glow ? 0.5 : 0.07,
                                 fillTop:glow ? "0F2435" : "10273A",fillBottom:glow ? "0A1824" : "0C1D2C",
                                 stroke:glow ? "1B3E57" : "16324A",shimmer:glow || (!inventory && !modal))
    }
    private func header(w: CGFloat, top: CGFloat, title: String?, back: @escaping () -> Void, filter: @escaping () -> Void) -> some View {
        ZStack(alignment:.topLeading) {
            RpgInventoryNotchSurface(width:title == nil ? 262 : 254,depth:top+(title == nil ? 53 : 78),edge:-8,radius:64,hanging:true,glow:0.05,fillTop:"0A1825",fillBottom:"112739",stroke:"0F2334",shimmer:title == nil ? !inventory && !modal : inventory && !modal)
                .frame(width:w,height:top+(title == nil ? 65 : 90))
            RpgInventoryMagic(tint:title == nil ? "5CB8FF" : "6CC4FF",intensity:(title == nil ? !inventory && !modal : inventory && !modal) ? 0.3 : 0,rays:0,sparkle:0.5,originY:Float((top+(title == nil ? 16 : 26))/(top+(title == nil ? 71 : 90))),reach:title == nil ? 110 : 96,calm:calm,fadeEdges:true)
                .frame(width:w,height:top+(title == nil ? 71 : 90))
            HStack {
                iconButton("arrow-left", action:back)
                Spacer()
                if let title { RpgInventoryLabel(text:title,size:15,bold:true) }
                else {
                    HStack(spacing:8) {
                        RpgInventoryStyle.asset("bolt.png").resizable().frame(width:30,height:30)
                        RpgInventoryLabel(text:"Level:",size:18,bold:true)
                        RpgInventoryOdometer(value:entered ? "4" : "3",size:18,color:RpgInventoryStyle.azure)
                    }
                }
                Spacer();iconButton("list-filter",action:filter)
            }.frame(width:w-16,height:44).offset(x:8,y:top+(title == nil ? -6 : 8))
        }.frame(width:w,height:top+100,alignment:.topLeading)
    }
    private func iconButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button { act(action) } label: {
            RpgInventoryGlyph(name:icon,size:17).frame(width:40,height:40)
                .background(RpgInventoryStyle.gradient("0F2232","0A1824"),in:Circle())
                .overlay(Circle().stroke(RpgInventoryStyle.color("11283A"),lineWidth:1))
                .frame(width:44,height:44)
                .contentShape(Rectangle())
        }.buttonStyle(RpgInventoryPressStyle()).frame(width:44,height:44).accessibilityLabel(icon == "list-filter" ? "Sort or open inventory" : "Back")
    }
    private func chapter(w: CGFloat, h: CGFloat, top: CGFloat, bottom: CGFloat) -> some View {
        let cardTop = top+184, choicesTop = cardTop+199+31, slotsTop = choicesTop+198+24
        return ZStack(alignment:.topLeading) {
            RpgInventoryMagic(tint:"7FC8FF",dust:!inventory && !modal ? 0.32 : 0,calm:calm).frame(width:w,height:h)
            header(w:w,top:top,title:nil,back:{},filter:{inventory=true}).zIndex(2)
            RpgInventoryMeter(value:entered ? xp : 0, calm:calm)
                .frame(width:w-32,height:24).offset(x:16,y:top+73).allowsHitTesting(false)
            HStack(spacing:10) {
                ForEach(Array(zip(["orb-heart","orb-coin","orb-flame","orb-drop"],stats)),id:\.0) { icon,value in
                    ZStack(alignment:.topLeading) {
                        RpgInventoryStyle.asset(icon+".png").resizable().frame(width:34,height:34).offset(x:-1,y:-1)
                        RpgInventoryOdometer(value:value,size:13)
                            .frame(width:(w-62)/4-40,height:32).offset(x:32)
                    }.frame(width:(w-62)/4,height:32,alignment:.topLeading)
                        .background(RpgInventoryStyle.gradient("12293B","0B1B29"),in:Capsule())
                        .overlay(Capsule().stroke(RpgInventoryStyle.color("17354D"),lineWidth:1))
                }
            }.modifier(RpgInventoryReveal(entered:entered,delay:0.08,y:10,scale:0.8,calm:calm)).offset(x:16,y:top+122)
            ZStack(alignment:.top) {
                panel()
                RpgInventoryHaze(calm:calm).frame(width:w-30,height:174).offset(y:24)
                RpgInventorySeal(calm:calm).frame(width:164,height:164).offset(y:29)
                RpgInventoryLabel(text:"CHAPTER 3",size:13,bold:true).frame(width:w-28,height:29).offset(y:1)
                RpgInventoryQuote(entered:entered,calm:calm)
                    .frame(width:w-132,height:150).offset(y:35)
            }.frame(width:w-28,height:199).modifier(RpgInventoryReveal(entered:entered,delay:0.18,y:18,scale:0.97,calm:calm)).offset(x:14,y:cardTop)
            ForEach(0..<3,id:\.self) { i in
                Button { if i != choice { act { choice=i
                    Task { @MainActor in
                        try? await Task.sleep(for:.seconds(0.2))
                        chapterBurstPoint=CGPoint(x:w-58,y:choicesTop+CGFloat(i)*71+28);chapterBurstPower=0.24;chapterBurst=Date()
                    }
                } } } label: {
                    ZStack {
                        if choice == i {
                            RpgInventoryGameFill().clipShape(RoundedRectangle(cornerRadius:12))
                                .matchedGeometryEffect(id:"answer",in:selection)
                                .shadow(color:RpgInventoryStyle.azure.opacity(0.33),radius:14,y:8)
                            RpgInventorySheen(calm:calm).clipShape(RoundedRectangle(cornerRadius:12))
                        } else { RoundedRectangle(cornerRadius:12).fill(RpgInventoryStyle.gradient("0D2132","11283B")) }
                        RpgInventoryLabel(text:answers[i],size:15,bold:true,color:choice == i ? .white : RpgInventoryStyle.color("E4EEF6"))
                    }.overlay(RoundedRectangle(cornerRadius:12).stroke(RpgInventoryStyle.color(choice == i ? "9EDCFF" : "11293C").opacity(choice == i ? 0.4 : 1),lineWidth:1)).contentShape(Rectangle())
                }.buttonStyle(RpgInventoryPressStyle()).frame(width:w-56,height:56).modifier(RpgInventoryReveal(entered:entered,delay:0.5+Double(i)*0.07,y:14,scale:0.985,calm:calm)).offset(x:28,y:choicesTop+CGFloat(i)*71)
            }
            RpgInventoryMagic(tint:"8FD8FF",calm:calm,burst:chapterBurst,point:chapterBurstPoint,power:chapterBurstPower).frame(width:w,height:h)
            ForEach(0..<3,id:\.self) { i in
                Button { if i == 1 { act { open(equipped) } } } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius:16).fill(RpgInventoryStyle.gradient("0F2437","0B1C2A"))
                        if i != 1 {
                            Circle().fill(RpgInventoryStyle.color(i == 0 ? "FF5A2E" : "5E8BFF").opacity(0.25)).blur(radius:12).padding(10)
                            RpgInventoryStyle.asset(i == 0 ? "shield.png" : "drop.png").resizable().scaledToFit().frame(width:i == 0 ? 52 : 48,height:52)
                        } else if let p = RpgInventoryPotion.named(equipped) {
                            RpgInventoryBottle(potion:p,impulse:impulse,force:sloshForce,live:!inventory && !modal,glow:0.45)
                                .frame(width:67,height:80).offset(y:-8.8).opacity(liftedID == p.id ? 0 : 1)
                        } else { RpgInventoryGlyph(name:"plus",size:24).foregroundStyle(RpgInventoryStyle.muted) }
                    }.overlay(RoundedRectangle(cornerRadius:16).stroke(RpgInventoryStyle.color("10263A"),lineWidth:1)).contentShape(Rectangle())
                }.buttonStyle(RpgInventoryPressStyle()).frame(width:71,height:71).modifier(RpgInventoryReveal(entered:entered,delay:0.72+Double(i)*0.06,y:16,scale:0.85,calm:calm)).offset(x:w/2-118.5+CGFloat(i)*83,y:slotsTop)
            }
            tabBar(w:w,bottom:bottom).offset(y:h-bottom-42)
        }.frame(width:w,height:h,alignment:.topLeading)
    }
    private func tabBar(w: CGFloat, bottom: CGFloat) -> some View {
        let ids = ["you","talents","history","voyage","diary"], labels = ["You","Talents","History","Voyage","Diary"]
        let column = (w-16)/5, cx = 8+column*(CGFloat(tab)+0.5), edge = tab == 0 || tab == 4
        return ZStack(alignment:.topLeading) {
            RpgInventoryNotchSurface(width:92,depth:edge ? 0 : 15,edge:15,radius:26,center:cx,glow:0.1,fillTop:"0C1E2D",fillBottom:"07111A",stroke:"122C40",shimmer:false)
            RoundedRectangle(cornerRadius:18)
                .fill(LinearGradient(stops:[.init(color:RpgInventoryStyle.color("1E4A6C"),location:0),.init(color:RpgInventoryStyle.color("12324B"),location:0.55),.init(color:RpgInventoryStyle.color("0B1E2E").opacity(0),location:1)],startPoint:.top,endPoint:.bottom))
                .frame(width:70,height:edge ? 48 : 63).offset(x:cx-35,y:edge ? 18 : 3)
            ForEach(0..<5,id:\.self) { i in
                Button { act { tab=i;if i == 0 { inventory=true } } } label: {
                    ZStack(alignment:.topLeading) {
                        ZStack {
                            RpgInventoryStyle.asset("tab-"+ids[i]+".png").resizable().opacity(i == tab ? 0 : 0.92)
                            RpgInventoryStyle.asset("tab-"+ids[i]+"-on.png").resizable().opacity(i == tab ? 1 : 0)
                        }.frame(width:26,height:26).offset(x:column/2-13,y:19)
                        RpgInventoryLabel(text:labels[i],size:11,bold:i == tab,color:i == tab ? RpgInventoryStyle.text : RpgInventoryStyle.muted)
                            .frame(width:column,height:16).offset(y:44)
                    }.frame(width:column,height:70,alignment:.topLeading).contentShape(Rectangle())
                }.buttonStyle(RpgInventoryPressStyle()).offset(x:8+CGFloat(i)*column)
            }
        }.frame(width:w,height:bottom+42)
    }
    private func inventoryScreen(w: CGFloat, h: CGFloat, top: CGFloat) -> some View {
        let cw = (w-24-28-13)/2, ch = (cw*1.16).rounded()
        return ZStack(alignment:.topLeading) {
            backdrop(w:w,h:h)
            RpgInventoryMagic(tint:"8FD0FF",dust:!modal ? 0.3 : 0,calm:calm).frame(width:w,height:h)
            header(w:w,top:top,title:"INVENTORY",back:{inventory=false;tab=2},filter:{toggleSort()}).zIndex(2)
                ZStack(alignment:.topLeading) {
                    RoundedRectangle(cornerRadius:18).fill(RpgInventoryStyle.gradient("0B1C2A","091621"))
                        .overlay(RoundedRectangle(cornerRadius:18).stroke(RpgInventoryStyle.color("12293B"),lineWidth:1))
                    ForEach(RpgInventoryPotion.all) { p in
                        let i = ordered.firstIndex { $0.id == p.id } ?? 0
                        inventoryCard(p,width:cw,height:ch)
                            .offset(x:14+CGFloat(i%2)*(cw+13),y:14+CGFloat(i/2)*(ch+18))
                    }
                }.frame(width:w-24,height:ch*3+36+28,alignment:.topLeading).offset(x:12,y:top+92)
        }.frame(width:w,height:h,alignment:.topLeading)
            .onAppear {
                for (i,p) in ordered.enumerated() {
                    Task { @MainActor in
                        try? await Task.sleep(for:.seconds(0.42+Double(i)*0.055))
                        guard inventory else { return }
                        cardImpulses[p.id]=RpgInventoryImpulse(date:Date(),force:i%2 == 0 ? 1.8 : -1.8)
                    }
                }
            }
    }
    private func inventoryCard(_ p: RpgInventoryPotion, width: CGFloat, height: CGFloat) -> some View {
        Button { act { open(p.id) } } label: {
            ZStack(alignment:.top) {
                RoundedRectangle(cornerRadius:14).fill(RpgInventoryStyle.gradient("0E2232","0A1825"))
                RpgInventoryBottle(potion:p,impulse:cardImpulses[p.id]?.date ?? .distantPast,force:cardImpulses[p.id]?.force ?? 0,live:!modal,glow:0.7,aura:0.85)
                    .frame(width:width-2,height:height-44).offset(x:1,y:1).opacity(liftedID == p.id ? 0 : 1)
                HStack(spacing:4) {
                    RpgInventoryLabel(text:p.name,size:13,bold:true).lineLimit(1)
                    RpgInventoryLabel(text:"x \(p.qty)",size:13,bold:true,color:RpgInventoryStyle.gold).fixedSize()
                }.frame(width:width-14,height:18).offset(y:height-48)
                RpgInventoryLabel(text:p.effect,size:10,color:RpgInventoryStyle.muted).lineLimit(1).frame(width:width-12).offset(y:height-27)
                if equipped == p.id {
                    RpgInventoryGlyph(name:"check",size:13).frame(width:22,height:22).background { RpgInventoryGameFill().clipShape(Circle()) }.frame(maxWidth:.infinity,alignment:.trailing).padding(9)
                }
            }.overlay(RoundedRectangle(cornerRadius:14).stroke(RpgInventoryStyle.color(equipped == p.id ? "3FB6FF" : "142D41").opacity(equipped == p.id ? 0.54 : 1),lineWidth:1)).contentShape(Rectangle())
        }.buttonStyle(RpgInventoryPressStyle()).frame(width:width,height:height)
    }
    private func potionModal(w: CGFloat, h: CGFloat, top: CGFloat) -> some View {
        let panelW = w-28, cardW = min(228,panelW-100), cardH:CGFloat = 372
        let total:CGFloat = 510, panelTop = max(top+96,(h-total)/2+22), stride = cardW+16
        return ZStack(alignment:.topLeading) {
            Button { act { close(save:false) } } label: { RpgInventoryStyle.color("020A12").opacity(0.38) }.buttonStyle(.plain).frame(width:w,height:h)
            RpgInventoryMagic(tint:RpgInventoryPotion.all[modalIndex].tint,intensity:1,dust:0.45,originY:Float((panelTop+4)/h),reach:170,calm:calm).frame(width:w,height:h)
            panel(140,depth:28,radius:24,glow:true).frame(width:panelW,height:total).offset(x:14,y:panelTop)
            RpgInventoryLabel(text:"Potions",size:15,bold:true).frame(width:panelW,height:28).offset(x:14,y:panelTop+2)
            ZStack(alignment:.topLeading) {
                ForEach(Array(RpgInventoryPotion.all.enumerated()),id:\.element.id) { i,p in
                    let signed = CGFloat(i-modalIndex)-drag/stride, d = min(abs(signed),2), e = pow(min(d,1),1.6)
                    modalCard(p,width:cardW,height:cardH,focused:i == modalIndex,parallax:-max(-1.4,min(1.4,signed))*18)
                        .accessibilityHidden(i != modalIndex)
                        .scaleEffect(1-0.08*e-0.04*max(0,d-1))
                        .opacity(1-0.42*e-0.45*max(0,d-1))
                        .offset(x:18+CGFloat(i-modalIndex)*stride+drag,y:6)
                }
            }.frame(width:panelW-4,height:428,alignment:.topLeading).clipped()
                .mask(LinearGradient(stops:[.init(color:.clear,location:0),.init(color:.white,location:0.045),.init(color:.white,location:0.88),.init(color:.clear,location:1)],startPoint:.leading,endPoint:.trailing))
                .offset(x:16,y:panelTop+40)
                .accessibilityElement(children:.contain)
                .accessibilityLabel("Potions carousel")
                .accessibilityAdjustableAction { direction in
                    act {
                        switch direction {
                        case .increment: modalIndex=min(4,modalIndex+1)
                        case .decrement: modalIndex=max(0,modalIndex-1)
                        @unknown default: break
                        }
                        impulse=Date()
                    }
                }
                .gesture(DragGesture(minimumDistance:8).onChanged { v in
                    touch(); let over = (modalIndex == 0 && v.translation.width > 0) || (modalIndex == 4 && v.translation.width < 0)
                    let next = v.translation.width * (over ? 0.3 : 1)
                    let now = Date(), dt = now.timeIntervalSince(dragSample)
                    dragVelocity = dt < 0.3 ? Double(next-drag)/max(dt,0.001) : 0
                    dragSample = now; drag = next
                }.onEnded { v in
                    let projection = drag + max(-160,min(160,(v.predictedEndTranslation.width-v.translation.width)*0.5))
                    act { if abs(projection)>stride*0.26 { modalIndex=max(0,min(4,modalIndex+(projection < 0 ? 1 : -1))) };sloshForce=max(-4,min(4,dragVelocity/600));dragVelocity=0;drag=0;impulse=Date() }
                })
            HStack(spacing:12) {
                gameButton("Cancel",tone:"steel") { close(save:false) }.frame(width:(panelW-44)/2.45)
                gameButton("Save Changes") { close(save:true) }.frame(width:(panelW-44)*1.45/2.45)
            }.frame(width:panelW-32,height:52).offset(x:30,y:panelTop+438)
            RpgInventoryMagic(tint:RpgInventoryPotion.all[modalIndex].tint,calm:calm,burst:modalBurst,point:modalBurstPoint,power:0.55).frame(width:w,height:h)
            Button { act { close(save:false) } } label: { RpgInventoryGlyph(name:"x",size:22).frame(width:44,height:44).contentShape(Rectangle()) }.buttonStyle(RpgInventoryPressStyle()).offset(x:w-54,y:top+2).accessibilityLabel("Dismiss potions")
        }.frame(width:w,height:h,alignment:.topLeading).transition(.identity)
    }
    private func modalCard(_ p: RpgInventoryPotion,width:CGFloat,height:CGFloat,focused:Bool,parallax:CGFloat) -> some View {
        let wellH = (height*0.42).rounded(), bh = (wellH*1.2).rounded()
        return ZStack(alignment:.top) {
            RoundedRectangle(cornerRadius:18).fill(RpgInventoryStyle.gradient("11283A","0B1B29"))
            RoundedRectangle(cornerRadius:13).fill(RpgInventoryStyle.gradient("0A1724","0C1D2C")).frame(width:width-12,height:wellH).offset(x:1,y:7)
            ZStack(alignment:.topLeading) { Group {
                RpgInventoryBottle(potion:p,impulse:impulse,force:sloshForce,velocity:dragVelocity,live:abs((RpgInventoryPotion.all.firstIndex{$0.id == p.id} ?? 0)-modalIndex)<=1,glow:focused ? 1 : 0.5,aura:focused ? 1 : 0.5)
                    .opacity(flyerID == p.id ? 0 : 1)
            }.frame(width:width-12,height:bh).offset(x:parallax,y:(6+wellH/2-bh*0.56).rounded()-6)
            }.frame(width:width-12,height:wellH,alignment:.topLeading).clipShape(RoundedRectangle(cornerRadius:13)).offset(x:1,y:7)
            RpgInventoryLabel(text:p.name,size:15,bold:true).lineLimit(1).frame(width:width-26,height:20,alignment:.top).offset(y:wellH+16)
            RpgInventoryLabel(text:p.desc,size:11,color:RpgInventoryStyle.muted).lineLimit(2).multilineTextAlignment(.center).frame(width:width-30,height:30,alignment:.top).offset(y:wellH+38)
            VStack(spacing:5) {
                statRow("orb-attack","Attack",p.attack)
                statRow("orb-defense","Defense",p.defense)
                statRow("orb-magic","Magic",p.magic)
            }.frame(width:116).offset(y:233)
            gameButton(pending == p.id ? "UnEquip Item" : "Equip Item",tone:pending == p.id ? "ember" : "azure",icon:pending == p.id ? "x" : "check",size:14) {
                if !focused { modalIndex=RpgInventoryPotion.all.firstIndex{$0.id == p.id} ?? 0 }
                else {
                    let on=pending != p.id;pending=on ? p.id : nil;impulse=Date();sloshForce=on ? 2.2 : -2.2
                    if on { let rect=modalBottleRect();modalBurstPoint=CGPoint(x:rect.midX,y:rect.minY+rect.height*0.55);modalBurst=Date() }
                }
            }.frame(width:width-26,height:40).offset(y:height-53)
        }.frame(width:width,height:height).overlay(RoundedRectangle(cornerRadius:18).stroke(RpgInventoryStyle.color(pending == p.id ? "5CC4FF" : "1A3A52").opacity(pending == p.id ? 0.6 : 1),lineWidth:1))
            .shadow(color:.black.opacity(focused ? 0.4 : 0),radius:20,y:14)
    }
    private func statRow(_ icon:String,_ label:String,_ value:Int) -> some View {
        HStack(spacing:6) {
            RpgInventoryStyle.asset(icon+".png").resizable().frame(width:22,height:22)
            RpgInventoryLabel(text:label,size:13).fixedSize()
            RpgInventoryLabel(text:"+ \(value)",size:13,bold:true,color:RpgInventoryStyle.gold).fixedSize()
        }.frame(width:116,height:22,alignment:.leading)
    }
    private func gameButton(_ label:String,tone:String="azure",icon:String?=nil,size:CGFloat=15,action:@escaping () -> Void) -> some View {
        Button { act(action) } label: {
            HStack(spacing:7) {
                if let icon { RpgInventoryGlyph(name:icon,size:size+1) }
                RpgInventoryLabel(text:label,size:size,bold:true,color:.white).fixedSize()
            }.frame(maxWidth:.infinity,maxHeight:.infinity).contentShape(Rectangle())
                .background {
                    if tone == "steel" { RoundedRectangle(cornerRadius:14).fill(RpgInventoryStyle.gradient("627F94","475F72")) }
                    else { RpgInventoryGameFill(ember:tone == "ember").clipShape(RoundedRectangle(cornerRadius:14)) }
                }
                .shadow(color:(tone == "ember" ? RpgInventoryStyle.color("F04A30") : RpgInventoryStyle.azure).opacity(tone == "steel" ? 0 : 0.33),radius:10,y:6)
        }.buttonStyle(RpgInventoryPressStyle())
    }
}

struct RpgInventoryPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var calm
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed && !calm ? 0.965 : 1)
            .animation(calm ? nil : .spring(response:0.22,dampingFraction:0.84),value:configuration.isPressed)
    }
}
struct RpgInventoryGlyph: View {
    let name:String
    var size:CGFloat = 20
    private var glyph:String { ["arrow-left":"\u{e04c}","list-filter":"\u{e465}","x":"\u{e1b2}","check":"\u{e070}","plus":"\u{e141}"][name] ?? "" }
    var body: some View {
        RpgInventoryLabel(text:glyph,size:size,icons:true).fixedSize()
    }
}
