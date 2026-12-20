__int64 *__fastcall sub_384F4(__int64 a1, _QWORD *a2, _QWORD *a3)
{
  __int64 v3; // x20
  __int64 *v4; // x0
  __int64 v5; // x26
  __int64 v6; // x23
  __int64 v7; // x0
  unsigned __int16 v8; // w28
  unsigned int v9; // w21
  unsigned __int64 v10; // x19
  _QWORD *i; // x29
  unsigned __int64 v12; // x25
  __int64 v13; // x19
  _QWORD *v14; // x21
  __int64 *result; // x0
  __int64 v16; // x0
  _BYTE *v17; // x1
  _BYTE *v18; // x27
  unsigned int v19; // w26
  __int64 v20; // x28
  __int64 v21; // x23
  _QWORD *v22; // x20
  unsigned __int64 v23; // x21
  _QWORD *v24; // x19
  __int64 v25; // x0
  __int64 v26; // x29
  __int64 v27; // x27
  char v28; // cf
  __int64 v29; // x29
  __int64 v30; // x0
  __int64 v31; // x23
  __int64 v32; // x9
  __int64 v33; // x24
  __int64 v34; // x0
  char v35; // w21
  const char *v36; // x0
  __int64 v37; // x22
  int v38; // w26
  __int64 v39; // x0
  __int64 v40; // x0
  __int64 v41; // x0
  __int64 v42; // x0
  __int64 v43; // x1
  __int64 v44; // x2
  __int64 v45; // x0
  __int64 v46; // x0
  _BYTE *v47; // [xsp+50h] [xbp-110h]
  __int64 v48; // [xsp+60h] [xbp-100h]
  __int64 *v49; // [xsp+68h] [xbp-F8h]
  __int64 v52; // [xsp+F0h] [xbp-70h]
  __int64 *v53; // [xsp+F8h] [xbp-68h]

  v4 = (__int64 *)sub_3E774();
  v5 = *v4;
  v6 = *v4 - 16;
  *v4 = v6;
  v52 = qword_571A8;
  v53 = v4;
  *(_QWORD *)(v5 - 8) = qword_571A8;
  v7 = sub_1E6E0();
  if ( byte_72415 != 0 )
    v8 = dword_5BE80;
  else
    v8 = 0;
  if ( byte_72415 != 0 )
    v9 = dword_5BE80 + 1;
  else
    v9 = v7;
LABEL_13:
  if ( v9 > v8 )
  {
    v10 = 0;
    for ( i = (_QWORD *)((char *)&unk_60728 + 3080 * v8); ; i += 3 )
    {
      if ( v10 >= *((unsigned int *)&unk_60728 + 770 * v8 + 768) )
      {
        ++v8;
        goto LABEL_13;
      }
      v7 = sub_3EB04(*i, qword_55EF0, v6);
      if ( (v7 & 0x8000000000000000uLL) == 0 )
      {
        v12 = v7;
        v7 = sub_29C44(v3, *(_QWORD *)(v5 - 16) + 56LL);
        if ( v7 == 0 )
          break;
      }
      ++v10;
    }
    *a2 = i[1];
    *a3 = *i;
    goto LABEL_18;
  }
  v12 = 0x800000000000000EuLL;
  v7 = sub_286C4(v7);
  if ( (_BYTE)v7 == 0 )
  {
LABEL_18:
    v14 = (_QWORD *)(v5 - 8);
    v13 = v52;
    goto LABEL_19;
  }
  v7 = sub_3E56C(v7);
  v14 = (_QWORD *)(v5 - 8);
  v13 = v52;
  if ( (_BYTE)v7 != 0 )
    v7 = sub_3E968();
LABEL_19:
  if ( v13 == *v14 )
  {
    *v53 = v5;
    return (__int64 *)v12;
  }
  v16 = sub_D774(v7);
  v18 = v17;
  v19 = v16;
  result = (__int64 *)sub_1370(v16);
  v20 = *result;
  v21 = *result - 16;
  if ( v19 == -1 )
    v19 = 0;
  *result = v21;
  v22 = (_QWORD *)((char *)&unk_60728 + 3080 * (int)v19);
  v23 = 0;
  v48 = qword_571A8;
  v49 = result;
  v24 = v22 + 384;
  v47 = v18;
  *(_QWORD *)(v20 - 8) = qword_571A8;
  *v18 = 0;
  while ( v23 < *(unsigned int *)v24 )
  {
    v25 = sub_3EB04(*v22, qword_55EF0, v21);
    if ( v25 < 0 )
    {
      v29 = v25;
      result = (__int64 *)sub_286C4(v25);
      if ( (_BYTE)result != 0 )
      {
        result = (__int64 *)sub_3E6E8();
        if ( (_BYTE)result != 0 )
          result = (__int64 *)sub_2824C(
                                0x400000,
                                "Error getting the partition record for Lun %d and Handle: %d : %r\n",
                                v19,
                                (unsigned int)v23,
                                v29);
      }
    }
    else
    {
      v26 = *(_QWORD *)(v20 - 16) + 56LL;
      v27 = sub_29B34("b");
      sub_3E58C();
      if ( v28 )
        sub_2AB8C("StrLen", 800);
      result = (__int64 *)sub_29CF4(v26, "b", v27);
      if ( result == nullptr )
      {
        result = (__int64 *)sub_286C4(0);
        if ( (_BYTE)result != 0 )
        {
          result = (__int64 *)sub_3E6E8();
          if ( (_BYTE)result != 0 )
            result = (__int64 *)sub_3E904();
        }
        *v47 = 1;
        break;
      }
    }
    ++v23;
    v22 += 3;
  }
  if ( v48 == *(_QWORD *)(v20 - 8) )
  {
    *v49 = v20;
    return result;
  }
  v30 = sub_D774(result);
  v31 = *(_QWORD *)sub_3E890(v30);
  *(_QWORD *)sub_3E804() = v31 - 608;
  v33 = *(_QWORD *)(v32 + 424);
  *(_QWORD *)(v31 - 8) = v33;
  v34 = sub_1E188("b");
  v35 = v34;
  if ( (unsigned __int64)sub_3E6AC(v34) >= 0x24 )
  {
    v36 = "Invalid partition name";
LABEL_41:
    result = (__int64 *)sub_38224(v36);
    goto LABEL_42;
  }
  sub_2AA5C(qword_55EF0, v31 - 592);
  if ( (unsigned int)sub_1E5C() == 3 || (unsigned int)sub_1E5C() != 3 && (unsigned __int8)sub_12420() != 0 )
  {
    if ( (unsigned __int8)sub_228A8() == 0 )
    {
      v36 = "Erase is not allowed in Lock State";
      goto LABEL_41;
    }
    if ( (unsigned __int8)sub_228B8() == 0 && (unsigned __int8)sub_38A50(v31 - 592) != 0 )
    {
      v36 = "Erase is not allowed for Critical Partitions\n";
      goto LABEL_41;
    }
  }
  v37 = sub_29B34(L"avb_custom_key");
  if ( (unsigned __int64)(2 * v37 + 2) >= 0x1F )
    ((void (*)(void))sub_3E574)();
  if ( sub_29CF4(v31 - 592, L"avb_custom_key", v37) != 0 )
  {
    if ( v35 != 0 )
      v38 = (unsigned __int8)sub_38AB8(v31 - 592, v31 - 600);
    else
      v38 = 0;
    sub_41524(v31 - 520, 512, "E", v31 - 592);
    v40 = sub_38BFC(v31 - 592);
    if ( v40 < 0 )
    {
      v45 = sub_38224("Check device console.");
      result = (__int64 *)sub_286C4(v45);
      if ( (_BYTE)result != 0 )
      {
        result = (__int64 *)sub_3E56C(result);
        if ( (_BYTE)result != 0 )
          result = (__int64 *)sub_3E928(0x80000000LL, "Couldn't erase image:  %r\n");
      }
      goto LABEL_42;
    }
    if ( v35 != 0 && v38 != 0 )
    {
      sub_3E59C();
      v41 = sub_3E58C();
      if ( v28 )
        sub_3E574(v41);
      v42 = sub_3E71C();
      v40 = sub_29CF4(v42, v43, v44);
      if ( v40 == 0 )
        v40 = sub_38D38(v31 - 600);
    }
  }
  else
  {
    v39 = sub_286C4(0);
    if ( (_BYTE)v39 != 0 )
    {
      v39 = sub_3E79C(v39);
      if ( (_BYTE)v39 != 0 )
        v39 = sub_3E794();
    }
    v40 = sub_233B8(v39);
    if ( v40 != 0 )
    {
      v36 = "Erasing avb_custom_key failed";
      goto LABEL_41;
    }
  }
  result = (__int64 *)sub_3E788(v40);
LABEL_42:
  if ( v33 == *(_QWORD *)(v31 - 8) )
  {
    *v24 = v31;
  }
  else
  {
    v46 = sub_D774(result);
    return (__int64 *)sub_38A50(v46);
  }
  return result;
}
