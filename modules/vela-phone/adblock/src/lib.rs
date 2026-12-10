use adblock::engine::Engine;
use jni::objects::{JClass, JString};
use jni::sys::{jboolean, jlong, jstring, JNI_FALSE, JNI_TRUE};
use jni::JNIEnv;
use std::collections::HashSet;
use std::sync::Mutex;

fn text(env: &mut JNIEnv, value: &JString) -> String {
    env.get_string(value).map(Into::into).unwrap_or_default()
}

fn reply(env: &mut JNIEnv, value: &str) -> jstring {
    env.new_string(value).map(|s| s.into_raw()).unwrap_or(std::ptr::null_mut())
}

fn engine<'a>(handle: jlong) -> Option<&'a Mutex<Engine>> {
    if handle == 0 {
        None
    } else {
        Some(unsafe { &*(handle as *const Mutex<Engine>) })
    }
}

#[no_mangle]
pub extern "system" fn Java_dev_neru_vela_Adblock_load(mut env: JNIEnv, _: JClass, path: JString) -> jlong {
    let path = text(&mut env, &path);
    let Ok(bytes) = std::fs::read(path) else { return 0 };
    let mut engine = Engine::new(true);
    if engine.deserialize(&bytes).is_err() {
        return 0;
    }
    Box::into_raw(Box::new(Mutex::new(engine))) as jlong
}

#[no_mangle]
pub extern "system" fn Java_dev_neru_vela_Adblock_free(_: JNIEnv, _: JClass, handle: jlong) {
    if handle != 0 {
        drop(unsafe { Box::from_raw(handle as *mut Mutex<Engine>) });
    }
}

#[no_mangle]
pub extern "system" fn Java_dev_neru_vela_Adblock_blocks(
    mut env: JNIEnv,
    _: JClass,
    handle: jlong,
    url: JString,
    source: JString,
    kind: JString,
) -> jboolean {
    let Some(engine) = engine(handle) else { return JNI_FALSE };
    let (url, source, kind) = (text(&mut env, &url), text(&mut env, &source), text(&mut env, &kind));
    let Ok(engine) = engine.lock() else { return JNI_FALSE };
    let result = engine.check_network_urls(&url, &source, &kind);
    if result.matched && (result.exception.is_none() || result.important) {
        JNI_TRUE
    } else {
        JNI_FALSE
    }
}

#[no_mangle]
pub extern "system" fn Java_dev_neru_vela_Adblock_hide(mut env: JNIEnv, _: JClass, handle: jlong, url: JString) -> jstring {
    let Some(engine) = engine(handle) else { return reply(&mut env, "") };
    let url = text(&mut env, &url);
    let resources = match engine.lock() {
        Ok(engine) => engine.url_cosmetic_resources(&url),
        Err(_) => return reply(&mut env, ""),
    };
    let mut out = if resources.generichide { String::from("0") } else { String::from("1") };
    for selector in resources.hide_selectors {
        out.push('\n');
        out.push_str(&selector);
    }
    reply(&mut env, &out)
}

#[no_mangle]
pub extern "system" fn Java_dev_neru_vela_Adblock_hidden(
    mut env: JNIEnv,
    _: JClass,
    handle: jlong,
    url: JString,
    classes: JString,
    ids: JString,
) -> jstring {
    let Some(engine) = engine(handle) else { return reply(&mut env, "") };
    let url = text(&mut env, &url);
    let classes: Vec<String> = text(&mut env, &classes).split_whitespace().map(String::from).collect();
    let ids: Vec<String> = text(&mut env, &ids).split_whitespace().map(String::from).collect();
    let selectors = match engine.lock() {
        Ok(engine) => {
            let exceptions: HashSet<String> = engine.url_cosmetic_resources(&url).exceptions;
            engine.hidden_class_id_selectors(&classes, &ids, &exceptions)
        }
        Err(_) => Vec::new(),
    };
    reply(&mut env, &selectors.join("\n"))
}
