__int64 __fastcall sub_1D64(__int64 a1, __int64 a2, char *a3, _DWORD *a4)
{
  __int64 *v4; // x23
  __int64 (__fastcall *v8)(void *, _QWORD, __int64 *); // x9
  __int64 v9; // x21
  __int64 v10; // x0
  int v12; // w8
  __int64 v13; // x0
  __int64 v14; // x30
  __int64 v15; // x20
  _BYTE *v16; // x8
  __int64 v17; // x9
  _DWORD *v18; // x0
  __int64 v19; // x0
  __int64 (__fastcall *v20)(void *, _QWORD, int *, __int64, __int64 *, __int64); // x7
  __int64 v21; // x0
  __int64 v22; // x30
  _BYTE *v23; // x1
  _BYTE *v24; // x20
  __int64 v25; // x19
  char v26[4]; // [xsp+Ch] [xbp-224h] BYREF
  __int64 v27; // [xsp+10h] [xbp-220h]
  _DWORD *v28; // [xsp+18h] [xbp-218h]
  _QWORD *v29; // [xsp+20h] [xbp-210h]
  __int64 v30; // [xsp+28h] [xbp-208h]
  unsigned int v31; // [xsp+38h] [xbp-1F8h] BYREF
  char v32[4]; // [xsp+3Ch] [xbp-1F4h] BYREF
  __int64 v33; // [xsp+40h] [xbp-1F0h] BYREF
  __int64 v34; // [xsp+48h] [xbp-1E8h]
  int v35; // [xsp+50h] [xbp-1E0h]
  int v36; // [xsp+58h] [xbp-1D8h] BYREF
  unsigned int v37; // [xsp+60h] [xbp-1D0h] BYREF
  __int64 v38; // [xsp+68h] [xbp-1C8h] BYREF
  unsigned int v39; // [xsp+78h] [xbp-1B8h]
  __int64 v40; // [xsp+80h] [xbp-1B0h] BYREF
  unsigned int v41; // [xsp+90h] [xbp-1A0h]
  _BYTE v42[16]; // [xsp+98h] [xbp-198h] BYREF
  __int64 v43; // [xsp+A8h] [xbp-188h] BYREF
  int v44; // [xsp+B0h] [xbp-180h] BYREF
  char v45; // [xsp+B4h] [xbp-17Ch] BYREF
  _BYTE v46[3]; // [xsp+B5h] [xbp-17Bh] BYREF
  _BYTE v47[32]; // [xsp+D8h] [xbp-158h] BYREF
  __int64 v48; // [xsp+F8h] [xbp-138h]
  __int64 *v49; // [xsp+108h] [xbp-128h]
  char *v50; // [xsp+110h] [xbp-120h]
  __int64 v51; // [xsp+118h] [xbp-118h]
  __int64 v52; // [xsp+120h] [xbp-110h]
  _DWORD *v53; // [xsp+128h] [xbp-108h]
  _QWORD v54[2]; // [xsp+130h] [xbp-100h] BYREF
  __int64 v55; // [xsp+140h] [xbp-F0h] BYREF
  int v56; // [xsp+148h] [xbp-E8h] BYREF
  _QWORD v57[6]; // [xsp+150h] [xbp-E0h] BYREF
  __int128 v58; // [xsp+180h] [xbp-B0h]
  _BYTE v59[28]; // [xsp+198h] [xbp-98h] BYREF
  _QWORD v60[4]; // [xsp+1D8h] [xbp-58h] BYREF
  __int64 v61; // [xsp+1F8h] [xbp-38h]
  __int64 vars0; // [xsp+230h] [xbp+0h] BYREF

  v61 = qword_E000;
  v56 = 0;
  memset(v60, 0, sizeof(v60));
  v55 = 0;
  v58 = 0u;
  v8 = *((__int64 (__fastcall **)(void *, _QWORD, __int64 *))off_E2D0 + 40);
  memset(v57, 0, sizeof(v57));
  v9 = v8(&unk_E098, 0, &v55);
  if ( v9 != 0 )
  {
    v10 = sub_5214(0x80000000LL, "VB: vb_get_image_hash: LocateProtocol unsuccessful! status: %d\n", v9);
    goto LABEL_3;
  }
  v4 = &qword_E000;
  v12 = dword_E158;
  if ( dword_E158 != 2 )
  {
    if ( dword_E158 == 1 )
      goto LABEL_16;
    if ( dword_E158 != 0 )
    {
      v10 = sub_5214(0x80000000LL, "Invalid state to boot!\n");
      v9 = 0x8000000000000001uLL;
      goto LABEL_3;
    }
  }
  v9 = (*(__int64 (__fastcall **)(__int64, void *))(v55 + 16))(v55, &unk_E028);
  if ( v9 != 0 )
  {
    v10 = sub_5214(0x80000000LL, "VB: vb_get_image_hash: HashInit unsuccessful! status: %d\n", v9);
    goto LABEL_3;
  }
  v9 = (*(__int64 (__fastcall **)(__int64, _QWORD, _QWORD))(v55 + 24))(v55, *(_QWORD *)a3, *((unsigned int *)a3 + 4));
  if ( v9 != 0 )
  {
    v10 = sub_5214(0x80000000LL, "VB: vb_get_image_hash: HashUpdate unsuccessful(img)! status: %d\n", v9);
    goto LABEL_3;
  }
  v9 = (*(__int64 (__fastcall **)(__int64, _BYTE *))(v55 + 32))(v55, v59);
  if ( v9 != 0 )
  {
    v10 = sub_5214(0x80000000LL, "VB: vb_get_image_hash: HashFinal unsuccessful! status = %d\n", v9);
    goto LABEL_3;
  }
  sub_4BA8(v60, a4, v59, a4);
  v12 = dword_E158;
LABEL_16:
  a3 = &byte_E1F0;
  LODWORD(v57[2]) = (unsigned __int8)word_E1E0;
  DWORD1(v58) = v12;
  DWORD2(v58) = (unsigned int)dword_E1F8 >> 11;
  *(_OWORD *)v57 = xmmword_9480;
  HIDWORD(v58) = dword_E1F8 & 0x7FF;
  sub_4BA8((char *)&v57[2] + 4, a4, v60, a4);
  v10 = (*(__int64 (__fastcall **)(__int64, _QWORD, _QWORD *, __int64, int *, __int64))(a2 + 24))(
          a2,
          (unsigned int)dword_E1F4,
          v57,
          64,
          &v56,
          4);
  if ( v10 != 0 || v56 != 0 )
  {
    v10 = sub_5214(0x80000000LL, "VB: SendBootState: cmd err, status: %d bs_req status: %d\n", v10, v56);
    v9 = 80;
  }
  else
  {
    v9 = 0;
  }
LABEL_3:
  if ( qword_E000 == v61 )
    return v9;
  v13 = sub_10D8(v10);
  v49 = v4;
  v50 = a3;
  v51 = v9;
  v52 = a2;
  v53 = a4;
  v54[0] = &vars0;
  v54[1] = v14;
  v48 = qword_E000;
  v44 = 0;
  v43 = 4;
  v36 = 0;
  v35 = 0;
  v33 = 0;
  v34 = 0;
  v32[0] = 0;
  v31 = 0;
  if ( (byte_E1F1 & 1) == 0 )
  {
    v13 = sub_5214(0x80000000LL, "VB: SendROT: only can be called after image verification!\n");
    goto LABEL_27;
  }
  if ( (unsigned int)(dword_E158 - 2) >= 2 )
  {
    if ( dword_E158 == 1 )
    {
      v16 = v46;
      v17 = 1;
      v45 = word_E1E0;
      while ( v17 != 36 )
      {
        *v16++ = 0;
        ++v17;
      }
      goto LABEL_37;
    }
    if ( dword_E158 == 0 )
    {
      v13 = (*((__int64 (__fastcall **)(void *, void *, _BYTE *))off_E200 + 3))(off_E200, &unk_E228, v42);
      v15 = v13;
      if ( v13 != 0 )
        goto LABEL_28;
      goto LABEL_32;
    }
LABEL_27:
    v15 = 80;
    goto LABEL_28;
  }
  if ( byte_E1F2 != 1 )
    goto LABEL_27;
  v13 = (*((__int64 (__fastcall **)(void *, void *, _BYTE *))off_E200 + 4))(off_E200, &unk_E258, v42);
  v15 = v13;
  if ( v13 != 0 )
    goto LABEL_28;
LABEL_32:
  v13 = (*((__int64 (__fastcall **)(void *, _BYTE *, __int64 *, __int64 *))off_E200 + 2))(off_E200, v42, &v40, &v38);
  v15 = v13;
  if ( v13 != 0 )
    goto LABEL_28;
LABEL_37:
  if ( dword_E158 == 1 )
  {
    v15 = sub_30FC(&v45, 36, v47, 2, 32);
    if ( v15 != 0 )
    {
      v13 = sub_5214(0x80000000LL, "VB: SendROT: vb_get_digest_unlocked_device unsuccessful! \n");
      goto LABEL_28;
    }
  }
  else
  {
    v15 = sub_2EEC(v40, v41, v38, v39, (unsigned __int16)word_E1E0, v47, 2, 32);
    if ( v15 != 0 )
    {
      v13 = sub_5214(0x80000000LL, "VB: SendROT: vb_get_digest_locked_device unsuccessful! \n");
      goto LABEL_28;
    }
  }
  v15 = (*((__int64 (__fastcall **)(void *, _QWORD, _UNKNOWN **))off_E2D0 + 40))(&unk_E0E8, 0, &off_E220);
  if ( v15 != 0 )
  {
    v13 = sub_5214(0x80000000LL, "VB: SendROT: Cannot locate gQcomQseecomProtocolGuid protocol\n");
    goto LABEL_28;
  }
  if ( dword_E1F4 == 0 )
  {
    if ( (*(__int64 (__fastcall **)(const __int16 *, void *, _QWORD, __int64 *, int *))(qword_E2F8 + 72))(
           L"keymaster",
           &unk_E038,
           0,
           &v43,
           &v44) != 0 )
    {
      v15 = (*((__int64 (__fastcall **)(void *, const char *, int *))off_E220 + 1))(off_E220, "keymaster", &v44);
      if ( v15 != 0 )
      {
        v13 = sub_5214(0x80000000LL, "VB: SendROT: QseecomStartApp failed status: %d\n", v15);
        goto LABEL_28;
      }
    }
    dword_E1F4 = v44;
  }
  v18 = (_DWORD *)sub_3D70(44);
  a4 = v18;
  if ( v18 == nullptr )
  {
    v13 = sub_5214(0x80000000LL, "VB: VB_SendROT: mem allocation for read_req failed!\n");
    goto LABEL_27;
  }
  *v18 = 513;
  v18[1] = 12;
  v18[2] = 32;
  sub_4BA8(v18 + 3, 44, v47, 32);
  v19 = (*((__int64 (__fastcall **)(void *, _QWORD, _DWORD *, __int64, unsigned int *, __int64))off_E220 + 3))(
          off_E220,
          (unsigned int)dword_E1F4,
          a4,
          44,
          &v37,
          4);
  if ( v19 != 0 || v37 != 0 )
  {
    sub_5214(0x80000000LL, "VB: SendROT: ROT cmd err, status: %d read_req status: %d\n", v19, v37);
  }
  else
  {
    v20 = *((__int64 (__fastcall **)(void *, _QWORD, int *, __int64, __int64 *, __int64))off_E220 + 3);
    v36 = 512;
    v21 = v20(off_E220, (unsigned int)dword_E1F4, &v36, 4, &v33, 20);
    if ( v21 == 0 && (_DWORD)v33 == 0 )
    {
      if ( HIDWORD(v34) >= 3 && (v15 = sub_1D64()) != 0 )
      {
        sub_5214(0x80000000LL, "QCOM_VB_SendROT: QCOM_VB_SendBootState fails!\n");
      }
      else
      {
        v15 = sub_38C0(v32);
        if ( v15 == 0 && v32[0] != 0 && dword_E158 != 0 )
        {
          v15 = sub_3A6C(10, &v31);
          if ( v15 == 0 )
          {
            if ( (unsigned __int8)sub_3A38(v31) != 0 )
            {
              v15 = sub_3978(0);
              if ( v15 != 0 )
              {
                sub_5214(0x80000000LL, "QCOM_VB_SendROT: set_fuse (TZ_HLOS_IMG_TAMPER_FUSE) fails!\n");
              }
              else
              {
                v15 = sub_3978(23);
                if ( v15 != 0 )
                  sub_5214(0x80000000LL, "QCOM_VB_SendROT: set_fuse (TZ_HLOS_TAMPER_NOTIFY_FUSE) fails!\n");
              }
            }
            else
            {
              sub_5214(
                0x80000000LL,
                "QCOM_VB_SendROT: TZ didn't support this feature! Version: major = %d, minor = %d, patch = %d\n",
                v31 >> 22,
                (v31 >> 12) & 0x3FF,
                v31 & 0x3FF);
              v15 = 0;
            }
          }
        }
      }
      goto LABEL_61;
    }
    sub_5214(0x80000000LL, "VB: Get KM Version cmd err, status: %d resp.status: %d\n", v21, (unsigned int)v33);
  }
  v15 = 80;
LABEL_61:
  v13 = sub_3E14(a4);
LABEL_28:
  if ( qword_E000 == v48 )
    return v15;
  sub_10D8(v13);
  v27 = v15;
  v28 = a4;
  v29 = v54;
  v30 = v22;
  v24 = v23;
  v26[0] = 0;
  if ( v23 == nullptr )
    return 80;
  v25 = sub_38C0(v26);
  if ( v25 != 0 )
    sub_5214(0x80000000LL, "VB: Is_Device_Secure: Cannot read security state\n");
  else
    *v24 = v26[0];
  return v25;
}
